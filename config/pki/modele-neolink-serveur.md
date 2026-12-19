# Modèle NeoLink-Serveur (WinRM HTTPS et RDP des serveurs membres)

## 1. Groupe des serveurs autorisés (SRV-ADMIN)
New-ADGroup -Name GG_PKI_Serveurs -GroupScope Global -GroupCategory Security -Path "OU=Groupes,OU=NEOLINK,DC=neolink,DC=internal"
Add-ADGroupMember GG_PKI_Serveurs -Members (Get-ADComputer SRV-SUBCA), (Get-ADComputer SRV-ADMIN)
# Les serveurs doivent redémarrer (ou klist -li 0x3e7 purge) pour prendre en compte leur appartenance

## 2. certtmpl.msc, dupliquer « Computer »
- Compatibility : CA Windows Server 2016, recipient Windows 10 / Server 2016
- General : NeoLink-Serveur, validité 1 an, renouvellement 6 semaines
- Subject Name : Build from AD, format « DNS name », SAN « DNS name »
- Cryptography : Key Storage Provider, RSA 2048, SHA256
- Extensions, Application Policies : Server Authentication + Client Authentication (déjà présents)
- Security : GG_PKI_Serveurs Read + Enroll + Autoenroll. Retirer Enroll à Domain Computers s'il est présent

## 3. Publier, en console locale de SRV-SUBCA
Add-CATemplate -Name "NeoLink-Serveur" -Force

## 4. GPO « PKI - Serveurs » liée à l'OU des serveurs
- AutoEnrollment AEPolicy=7
- RDP, HKLM\Software\Policies\Microsoft\Windows NT\Terminal Services, TemplateCertificate = NeoLink-Serveur
  (Admin Templates > Windows Components > Remote Desktop Services > RDS Host > Security > Server authentication certificate template)

## 5. WinRM HTTPS sur chaque serveur (console locale ou Invoke-Command)
$cert = Get-ChildItem Cert:\LocalMachine\My | Where-Object { $_.Subject -eq "CN=$([System.Net.Dns]::GetHostEntry('').HostName)" } | Sort-Object NotAfter -Descending | Select-Object -First 1
New-Item -Path WSMan:\localhost\Listener -Transport HTTPS -Address * -CertificateThumbPrint $cert.Thumbprint -Force
New-NetFirewallRule -DisplayName "WinRM HTTPS" -Direction Inbound -Protocol TCP -LocalPort 5986 -Action Allow
winrm enumerate winrm/config/listener

## 6. pfSense, ajouter 5986 à l'alias AD_Admin_TCP
## 7. Test depuis SRV-ADMIN
Enter-PSSession -ComputerName SRV-SUBCA.neolink.internal -UseSSL
