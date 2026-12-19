# Phase 2, HTTPS du proxy avec le modèle NeoLink-Web

Principe : la clé privée est générée sur SRV-DOCKER et n'en sort jamais. Seule la demande (CSR) part vers SRV-SUBCA, le certificat revient. Le modèle exige l'approbation d'un gestionnaire de certificats (« Demande validée par l'IT » dans le livrable).

## 1. Modèle NeoLink-Web (certtmpl.msc sur SRV-ADMIN), dupliquer « Web Server »
- Compatibility : CA Windows Server 2016, recipient Windows 10 / Server 2016
- General : NeoLink-Web, validité 1 an, renouvellement 6 semaines
- Request Handling : Signature, clé non exportable (sans effet ici, la clé est créée par openssl)
- Cryptography : Key Storage Provider, RSA, taille minimale 2048, SHA256
- Subject Name : Supply in the request (déjà par défaut)
- Issuance Requirements : cocher « CA certificate manager approval »
- Extensions, Application Policies : Server Authentication uniquement
- Security : Domain Admins Read + Enroll (déjà présents). Retirer Enroll aux autres groupes s'il y en a

## 2. Publier le modèle (console locale de SRV-SUBCA)
```powershell
Add-CATemplate -Name "NeoLink-Web" -Force
```

## 3. Clé et CSR (SRV-DOCKER)
```bash
sudo mkdir -p /opt/docker/nginx/certs && sudo chmod 700 /opt/docker/nginx/certs
cd /opt/docker/nginx/certs
sudo openssl req -new -newkey rsa:2048 -nodes -sha256 \
  -keyout neolink-web.key -out /tmp/neolink-web.csr \
  -subj "/CN=srv-docker.neolink.internal/O=NeoLink" \
  -addext "subjectAltName=DNS:srv-docker.neolink.internal,DNS:zabbix.neolink.internal,DNS:glpi.neolink.internal"
sudo chmod 600 neolink-web.key
sudo chmod 644 /tmp/neolink-web.csr
openssl req -in /tmp/neolink-web.csr -noout -text | grep -A1 "Subject Alternative"
```

## 4. Récupérer le CSR et l'envoyer sur SRV-SUBCA (SRV-ADMIN, PowerShell)
```powershell
New-Item -ItemType Directory -Force C:\PKI-Web | Out-Null
scp -P 2222 nathan@10.1.10.40:/tmp/neolink-web.csr C:\PKI-Web\
$s = New-PSSession -ComputerName SRV-SUBCA
Invoke-Command -Session $s { New-Item -ItemType Directory -Force C:\PKI-Web | Out-Null }
Copy-Item C:\PKI-Web\neolink-web.csr -Destination C:\PKI-Web\ -ToSession $s
```

## 5. Soumettre, approuver, récupérer (console locale de SRV-SUBCA)
```powershell
cd C:\PKI-Web
certreq -submit -attrib "CertificateTemplate:NeoLink-Web" -config "SRV-SUBCA\NeoLink Issuing CA" neolink-web.csr neolink-web.cer
# Réponse attendue : « Certificate request is pending: Taken Under Submission », noter le RequestId
certutil -resubmit <RequestId>          # approbation par le gestionnaire de certificats
certreq -retrieve -config "SRV-SUBCA\NeoLink Issuing CA" <RequestId> neolink-web.cer
certutil "-ca.cert" subca.cer           # certificat de l'AC émettrice, pour la chaîne
```

## 6. Ramener les certificats sur SRV-DOCKER (SRV-ADMIN, PowerShell)
```powershell
Copy-Item C:\PKI-Web\neolink-web.cer, C:\PKI-Web\subca.cer -Destination C:\PKI-Web\ -FromSession $s
Remove-PSSession $s
scp -P 2222 C:\PKI-Web\neolink-web.cer C:\PKI-Web\subca.cer nathan@10.1.10.40:/tmp/
```

## 7. Chaîne pour nginx (SRV-DOCKER)
```bash
cd /opt/docker/nginx/certs
# Les .cer peuvent être en Base64 ou en binaire (DER) : on accepte les deux
for f in neolink-web subca; do
  sudo openssl x509 -in /tmp/$f.cer -out $f.pem 2>/dev/null || sudo openssl x509 -inform DER -in /tmp/$f.cer -out $f.pem
done
sudo sh -c 'cat neolink-web.pem subca.pem > fullchain.pem'
sudo chmod 644 fullchain.pem
# Contrôles : la clé correspond au certificat, la chaîne est complète
sudo openssl x509 -in neolink-web.pem -noout -subject -issuer -enddate -ext subjectAltName
[ "$(sudo openssl x509 -in neolink-web.pem -noout -pubkey)" = "$(sudo openssl pkey -in neolink-web.key -pubout)" ] && echo "Clé OK"
rm -f /tmp/neolink-web.csr /tmp/neolink-web.cer /tmp/subca.cer
```

## 8. nginx et Compose
- Remplacer `/opt/docker/nginx/conf.d/neolink.conf` par la version HTTPS (fichier `neolink-https.conf`).
- Dans `/opt/docker/compose.yaml`, service `proxy` :
```yaml
    ports:
      - "80:80"                # redirection vers HTTPS uniquement
      - "443:443"
    volumes:
      - ./nginx/conf.d:/etc/nginx/conf.d:ro
      - ./nginx/certs:/etc/nginx/certs:ro
```
```bash
cd /opt/docker
sudo docker compose config --quiet && sudo docker compose up -d proxy
sudo docker compose exec proxy nginx -t
```

## 9. Pare-feu et tests
- SRV-FWL-1B règle 5 : TCP 443 vers DOCKER, retirer TCP 80.
- Depuis SRV-ADMIN : https://zabbix.neolink.internal et https://glpi.neolink.internal, cadenas sans alerte (la racine NeoLink Root CA est publiée dans l'AD).
- GLPI : Configuration > Générale > URL de l'application = `https://glpi.neolink.internal`.
