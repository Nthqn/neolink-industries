# Étape 4, préparation SRV-SUBCA (Server Core, PowerShell administrateur)

# --- a. Réseau, nom, domaine ---
Get-NetAdapter
New-NetIPAddress -InterfaceAlias "Ethernet0" -IPAddress 10.1.10.11 -PrefixLength 24 -DefaultGateway 10.1.10.254
Set-DnsClientServerAddress -InterfaceAlias "Ethernet0" -ServerAddresses 10.1.10.1,10.1.10.2
Rename-Computer -NewName SRV-SUBCA -Restart
# après redémarrage
Add-Computer -DomainName neolink.internal -Credential NEOLINK\Administrator -Restart

# --- b. IIS et dossier de publication ---
Install-WindowsFeature Web-Server -IncludeManagementTools
New-Item -ItemType Directory -Path C:\pki
New-WebVirtualDirectory -Site "Default Web Site" -Name pki -PhysicalPath C:\pki
# Autorise le "+" des noms de delta CRL
Set-WebConfigurationProperty -PSPath 'IIS:\Sites\Default Web Site\pki' -Filter /system.webServer/security/requestFiltering -Name allowDoubleEscaping -Value $true

# --- c. Fichiers de la racine (copiés depuis le disque de transfert, ici E:) ---
Copy-Item E:\*.crt, E:\*.crl C:\pki\
Get-ChildItem C:\pki

# --- d. Publication de la racine dans l'AD (compte Admins de l'entreprise) ---
$crt = (Get-ChildItem C:\pki\*.crt).FullName
$crl = (Get-ChildItem C:\pki\*.crl).FullName
certutil -dspublish -f "$crt" RootCA
certutil -dspublish -f "$crl" SRV-ROOTCA "NeoLink Root CA"
certutil -addstore -f root "$crt"
certutil -addstore -f root "$crl"

# --- Sur SRV-DC-01 (ou depuis SRV-ADMIN avec RSAT), alias DNS ---
# Add-DnsServerResourceRecordCName -ZoneName neolink.internal -Name pki -HostNameAlias SRV-SUBCA.neolink.internal -ComputerName SRV-DC-01

# --- e. Test depuis SRV-ADMIN ---
# Resolve-DnsName pki.neolink.internal
# Invoke-WebRequest "http://pki.neolink.internal/pki/<nom exact du .crl>" -UseBasicParsing | Select StatusCode
