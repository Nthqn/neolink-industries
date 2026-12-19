# SRV-FWL-1A : certificat de la webGUI et connexion LDAPS (comme 1B)

## 1. DNS (SRV-ADMIN, adm0)
```powershell
Add-DnsServerResourceRecordA -ComputerName SRV-DC-01 -ZoneName neolink.internal -Name srv-fwl-1a -IPv4Address 10.255.255.253
```

## 2. Flux de 1A vers les DC (webGUI de 1B, interface TRANSIT)
Le trafic émis par 1A entre dans 1B par TRANSIT (source 10.255.255.253). Créer l'alias **H_FWL_1A** (10.255.255.253), puis :

| N° | Action | Proto | Source | Destination | Port | Description |
|---|---|---|---|---|---|---|
| T1 | Pass | TCP/UDP | H_FWL_1A | H_DC | 53 | Résolution de neolink.internal par 1A |
| T2 | Pass | TCP | H_FWL_1A | H_DC | 636 | LDAPS de 1A (webGUI, puis FreeRADIUS) |
| T3 | Block + log | any | any | any | any | Refus par défaut |

## 3. Chaîne de confiance (webGUI de 1A)
System > Cert Manager > CAs > Add > « Import an existing Certificate Authority » : `NeoLink Root CA` puis `NeoLink Issuing CA`, certificat seul (pas de clé), comme sur 1B.

## 4. Certificat webGUI (modèle NeoLink-Web)
1. 1A, System > Cert Manager > Certificates > Add/Sign, Method **Create a Certificate Signing Request** :
   - Descriptive name : srv-fwl-1a ; Key RSA 2048 ; Digest SHA256 ; Common Name `srv-fwl-1a.neolink.internal`
   - Alternative Names : FQDN `srv-fwl-1a.neolink.internal`, IP `10.255.255.253` ; Certificate Type : Server
   - Save, puis exporter le CSR (icône « Export Request »).
2. SRV-ADMIN (adm0), même procédure que pour 1B :
   ```powershell
   certutil -CATemplates -config "SRV-SUBCA.neolink.internal\NeoLink Issuing CA" | findstr /i web   # nom exact du modèle
   certreq -submit -config "SRV-SUBCA.neolink.internal\NeoLink Issuing CA" -attrib "CertificateTemplate:NeoLink-Web" fwl-1a.csr fwl-1a.cer
   ```
   Si la demande est en attente : approuver dans certsrv.msc (Demandes en attente), puis `certreq -retrieve -config "..." <RequestId> fwl-1a.cer`.
3. 1A, Cert Manager > Certificates > crayon sur la demande > coller le contenu de fwl-1a.cer > **Update**.
4. System > Advanced > Admin Access > SSL/TLS Certificate : srv-fwl-1a. Save.
5. Test : https://srv-fwl-1a.neolink.internal depuis SRV-ADMIN, cadenas sans avertissement.

## 5. DNS de 1A pour neolink.internal
Services > DNS Resolver > **Domain Overrides** > Add : Domain `neolink.internal`, IP 10.1.10.1 puis une 2e entrée 10.1.10.2. Save, Apply.
Test : Diagnostics > DNS Lookup `srv-dc-01.neolink.internal` → 10.1.10.1.

## 6. LDAPS (identique à 1B, voir config/pki/pfsense-ldaps.md)
- System > User Manager > Authentication Servers > Add **AD-NeoLink** : `srv-dc-01.neolink.internal`, port 636, SSL/TLS Encrypted, Peer CA `NeoLink Issuing CA`, même compte de service `svc-pfsense`, même requête étendue (memberOf GG_ADM_T1_Serveurs).
- Groupe local GG_ADM_T1_Serveurs, scope Remote, privilège WebCfg - All pages.
- Diagnostics > Authentication avec adm1 → OK, puis bascule (System > User Manager > Settings > AD-NeoLink), test en fenêtre privée avec adm1 puis admin local.

## Dépannage constaté (09/12)
« Could not bind » alors que réseau, DNS, TLS et identifiants sont bons (ldapwhoami OK en Command Prompt) : php-fpm a gardé un contexte TLS initialisé avant l'import des AC. Console, option **16 Restart PHP-FPM**, puis retester. À faire systématiquement après un changement de CA sur un serveur LDAP.
