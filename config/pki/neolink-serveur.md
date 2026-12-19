# Template NeoLink-Serveur (RDP + WinRM HTTPS), inscription automatique

Cible : DC, serveurs Tier 0 (SUBCA, ADMIN), serveurs Tier 1. Les postes n'en reçoivent pas.

## 1. Groupe des serveurs (SRV-ADMIN, adm0)
```powershell
New-ADGroup GG_PKI_Serveurs -GroupScope Global -Path "OU=Groupes,OU=NEOLINK,DC=neolink,DC=internal" -Description "Serveurs membres autorises au template NeoLink-Serveur"
Get-ADComputer -Filter * -SearchBase "OU=Serveurs,OU=NEOLINK,DC=neolink,DC=internal" | ForEach-Object { Add-ADGroupMember GG_PKI_Serveurs $_ }
Get-ADGroupMember GG_PKI_Serveurs | Select-Object Name
```

## 2. Template (depuis SRV-ADMIN, SUBCA en Core)
Les templates sont stockés dans l'AD, la console se lance depuis SRV-ADMIN.
```powershell
Install-WindowsFeature RSAT-ADCS-Mgmt   # si certtmpl.msc absent
certtmpl.msc
```
Clic droit sur **Computer** > Duplicate Template.
- Compatibility : Certification Authority = Windows Server 2016, Certificate recipient = Windows 10 / Windows Server 2016
- General : Template display name `NeoLink-Serveur` (template name `NeoLink-Serveur`), validité 1 an, renouvellement 6 semaines
- Subject Name : Build from this Active Directory information, Subject name format = **DNS name**, cocher DNS name
- Extensions > Application Policies : Server Authentication + Client Authentication (déjà présents)
- Security :
  - Domain Computers : retirer Enroll (Read seulement)
  - Ajouter `GG_PKI_Serveurs` : Read, Enroll, Autoenroll
  - Ajouter `Domain Controllers` : Read, Enroll, Autoenroll
- Issuance Requirements : ne PAS cocher l'approbation (sinon l'autoenroll reste en attente)

Publier sur la CA (Core) :
```powershell
Invoke-Command -ComputerName SRV-SUBCA -ScriptBlock { Add-CATemplate -Name "NeoLink-Serveur" -Force; Get-CATemplate | Select-Object Name }
```
Attention : via Invoke-Command, erreur 0x800704DC (double saut, la CA ne peut pas réutiliser les identifiants pour écrire dans l'AD).
Méthode retenue : certsrv.msc sur SRV-ADMIN > clic droit Certification Authority (Local) > Retarget Certification Authority > Another computer > SRV-SUBCA.neolink.internal > Certificate Templates > New > Certificate Template to Issue > NeoLink-Serveur.
Alternative : `Add-CATemplate -Name NeoLink-Serveur -Force` directement en console sur SRV-SUBCA.

## 3. GPO C_RDP_Administration (déjà liée aux DC, Tier 0, Tier 1)
- Computer Config > Policies > Windows Settings > Security Settings > Public Key Policies > **Certificate Services Client - Auto-Enrollment** : Enabled, cocher « Renew expired… » et « Update certificates that use certificate templates »
- Computer Config > Policies > Administrative Templates > Windows Components > Remote Desktop Services > Remote Desktop Session Host > Security > **Server authentication certificate template** : Enabled, `NeoLink-Serveur`

## 4. Sur chaque serveur (ou via Invoke-Command)
Le jeton machine doit voir le nouveau groupe :
```powershell
klist purge -li 0x3e7
gpupdate /force
certutil -pulse
Get-ChildItem Cert:\LocalMachine\My | Where-Object { ($_.Extensions | Where-Object { $_.Oid.Value -eq '1.3.6.1.4.1.311.21.7' }).Format(0) -match 'NeoLink-Serveur' } | Select-Object Subject, NotAfter, Thumbprint
```
Si rien : redémarrer le serveur (prise en compte du groupe), puis refaire.

## 5. WinRM HTTPS
```powershell
$c = Get-ChildItem Cert:\LocalMachine\My | Where-Object { ($_.Extensions | Where-Object { $_.Oid.Value -eq '1.3.6.1.4.1.311.21.7' }).Format(0) -match 'NeoLink-Serveur' } | Sort-Object NotAfter -Descending | Select-Object -First 1
New-Item -Path WSMan:\localhost\Listener -Transport HTTPS -Address * -CertificateThumbPrint $c.Thumbprint -Force
New-NetFirewallRule -DisplayName "WinRM HTTPS (SRV-ADMIN)" -Direction Inbound -Protocol TCP -LocalPort 5986 -RemoteAddress 10.1.100.1 -Action Allow
```
pfSense : vérifier que TCP 5986 est dans l'alias `AD_Admin_TCP` (VLAN 100 vers VLAN 10).
Test depuis SRV-ADMIN :
```powershell
Enter-PSSession -ComputerName srv-subca.neolink.internal -UseSSL
```
Après renouvellement annuel, le listener garde l'ancienne empreinte : refaire `Set-Item WSMan:\localhost\Listener\<listener>\CertificateThumbprint`.

## 6. Test RDP
mstsc vers un serveur depuis SRV-ADMIN : cadenas > certificat émis par NeoLink Issuing CA (plus d'autosigné).
