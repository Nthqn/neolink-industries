# Certificat NeoLink-Web pour l'interface web de SRV-FWL-1B

Principe : la clé est créée par pfSense et ne le quitte pas. Seule la demande (.req) va sur SRV-SUBCA. Tout se fait depuis SRV-ADMIN.

## 0. Prérequis
```powershell
Resolve-DnsName srv-fwl-1b.neolink.internal
```
Si rien ne répond : créer l'enregistrement A avec l'adresse de l'interface VLAN 100 de SRV-FWL-1B (celle utilisée pour l'administration).
```powershell
Add-DnsServerResourceRecordA -ComputerName SRV-DC-01 -ZoneName neolink.internal -Name SRV-FWL-1B -IPv4Address <IP_VLAN100_FWL1B>
```

## 1. Importer la chaîne NeoLink dans pfSense (une seule fois par pare-feu)
Sur SRV-ADMIN, préparer les deux certificats d'AC au format PEM :
```powershell
cd C:\PKI-Web
# Écrit un certificat (.cer DER ou Base64, ou objet du magasin) en PEM
function Save-Pem($cert, $out) {
    "-----BEGIN CERTIFICATE-----`r`n" + [Convert]::ToBase64String($cert.RawData, 'InsertLineBreaks') + "`r`n-----END CERTIFICATE-----" | Set-Content $out -Encoding ascii
}
function Read-Cer($path) { [System.Security.Cryptography.X509Certificates.X509Certificate2]::new($path) }
# Export-Certificate plante (AccessViolationException) sur SRV-ADMIN : PEM écrit directement
$c = Get-ChildItem Cert:\LocalMachine\Root | Where-Object { $_.Subject -like "*NeoLink Root CA*" } | Select-Object -First 1
Save-Pem $c .\root.pem
Save-Pem (Read-Cer C:\PKI-Web\subca.cer) .\subca.pem      # subca.cer récupéré pour SRV-DOCKER
notepad .\root.pem ; notepad .\subca.pem
```
Dans pfSense, System > Cert. Manager > CAs > Add, deux fois, **la racine d'abord** :
- Descriptive name : `NeoLink Root CA`, puis `NeoLink Issuing CA`
- Method : Import an existing Certificate Authority
- Trust Store : cocher « Add this Certificate Authority to the Operating System Trust Store » (servira pour LDAPS)
- Certificate data : coller le contenu du .pem, **Private key data vide**
- Save. La ligne Issuing CA doit afficher « Issuer : NeoLink Root CA ».

## 2. Créer la demande dans pfSense
System > Cert. Manager > Certificates > Add/Sign
- Method : Create a Certificate Signing Request
- Descriptive name : `SRV-FWL-1B GUI`
- Key type : RSA, 2048. Digest : sha256
- Common Name : `srv-fwl-1b.neolink.internal`, Organization : `NeoLink`
- Certificate Type : Server Certificate
- Alternative Names : FQDN or Hostname = `srv-fwl-1b.neolink.internal`
- Save, puis sur la ligne de la demande, icône d'export de la demande : le fichier `SRV-FWL-1B GUI.req` arrive dans Téléchargements. Le renommer `fwl-1b.req` et le placer dans `C:\PKI-Web`.

## 3. Envoyer la demande sur SRV-SUBCA (SRV-ADMIN, PowerShell)
```powershell
$s = New-PSSession -ComputerName SRV-SUBCA
Copy-Item C:\PKI-Web\fwl-1b.req -Destination C:\PKI-Web\ -ToSession $s
```

## 4. Soumettre, approuver, récupérer (console locale de SRV-SUBCA)
```powershell
cd C:\PKI-Web
certreq -submit -attrib "CertificateTemplate:NeoLink-Web" -config "SRV-SUBCA\NeoLink Issuing CA" fwl-1b.req fwl-1b.cer
certutil -resubmit <RequestId>
certreq -retrieve -config "SRV-SUBCA\NeoLink Issuing CA" <RequestId> fwl-1b.cer
certutil -dump fwl-1b.cer | findstr /i "DNS Name= NotAfter Template"
```
Vérifier que le SAN contient bien `srv-fwl-1b.neolink.internal`.

## 5. Rapatrier et convertir (SRV-ADMIN)
```powershell
Copy-Item C:\PKI-Web\fwl-1b.cer -Destination C:\PKI-Web\ -FromSession $s
Remove-PSSession $s
Save-Pem (Read-Cer C:\PKI-Web\fwl-1b.cer) C:\PKI-Web\fwl-1b.pem    # redéfinir Save-Pem et Read-Cer (étape 1) si nouvelle fenêtre
notepad C:\PKI-Web\fwl-1b.pem
```

## 6. Compléter la demande dans pfSense
Certificates, ligne `SRV-FWL-1B GUI`, icône crayon (compléter la demande) : coller le PEM dans « Final certificate data », Update. La ligne doit afficher « Issuer : NeoLink Issuing CA ».

## 7. L'activer pour l'interface web
System > Advanced > Admin Access > SSL/TLS Certificate = `SRV-FWL-1B GUI`, Save. L'interface redémarre, recharger la page avec `https://srv-fwl-1b.neolink.internal`.

## 8. Contrôle
- Cadenas sans alerte depuis SRV-ADMIN, chaîne Root > Issuing > srv-fwl-1b.
- Ensuite seulement, on peut supprimer l'ancien certificat auto-signé `webConfigurator default` (Certificates), s'il n'est plus utilisé nulle part.
- Renouvellement : avant le 07/12/2027 (validité 1 an), même procédure.
