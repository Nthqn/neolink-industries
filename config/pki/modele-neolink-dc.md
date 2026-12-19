# Modèle NeoLink-DC (LDAPS et authentification Kerberos des DC)

Depuis SRV-ADMIN, compte Admins de l'entreprise.

## 1. Outils
Install-WindowsFeature RSAT-ADCS-Mgmt, GPMC

## 2. certtmpl.msc, dupliquer « Kerberos Authentication »
- Compatibilité : AC Windows Server 2016, destinataire Windows 10 / Server 2016
- Général : nom complet NeoLink-DC, validité 1 an, renouvellement 6 semaines, cocher « Publier le certificat dans Active Directory »
- Nom du sujet : construire à partir des informations AD, format Aucun, autre nom DNS uniquement
- Chiffrement : fournisseur de stockage de clés, RSA 2048 minimum, hachage SHA256
- Sécurité : Contrôleurs de domaine, Contrôleurs de domaine d'entreprise, Contrôleurs de domaine d'entreprise en lecture seule, Lecture + Inscription + Inscription automatique
- Modèles remplacés : Domain Controller, Domain Controller Authentication, Kerberos Authentication

## 3. Publier sur la Sub CA, en console locale de SRV-SUBCA (pas en WinRM, double saut)
Add-CATemplate -Name "NeoLink-DC" -Force; Get-CATemplate

## 4. GPO inscription automatique (liée à l'OU Domain Controllers)
New-GPO -Name "PKI - Inscription automatique DC" | New-GPLink -Target "OU=Domain Controllers,DC=neolink,DC=internal"
Set-GPRegistryValue -Name "PKI - Inscription automatique DC" -Key "HKLM\Software\Policies\Microsoft\Cryptography\AutoEnrollment" -ValueName AEPolicy -Type DWord -Value 7

## 5. Sur chaque DC (WinRM)
Invoke-Command -ComputerName SRV-DC-01,SRV-DC-02 { gpupdate /force; certutil -pulse; Start-Sleep 20; Get-ChildItem Cert:\LocalMachine\My | Select Subject, Issuer, NotAfter, @{n='Modele';e={($_.Extensions | ? {$_.Oid.FriendlyName -match 'Template'}).Format(0)}} }

## 6. Test LDAPS depuis SRV-ADMIN
$h='srv-dc-01.neolink.internal'; $t=New-Object Net.Sockets.TcpClient($h,636); $s=New-Object Net.Security.SslStream($t.GetStream()); $s.AuthenticateAsClient($h); $s.RemoteCertificate.Subject; $s.RemoteCertificate.Issuer; $t.Close()
