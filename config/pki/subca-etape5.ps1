# Étape 5, SRV-SUBCA, installation AD CS et demande de certificat
# Session en compte membre de « Administrateurs de l'entreprise »

# 0. La racine doit être approuvée (publiée dans l'AD à l'étape 4)
gpupdate /force
certutil -pulse
certutil -store -enterprise root | findstr /i "NeoLink"
Get-ChildItem Cert:\LocalMachine\Root | Where-Object Subject -like "*NeoLink*"

# 1. CAPolicy.inf de la Sub CA
@'
[Version]
Signature="$Windows NT$"

[Certsrv_Server]
RenewalKeyLength=4096
CRLPeriod=Weeks
CRLPeriodUnits=1
CRLDeltaPeriod=Days
CRLDeltaPeriodUnits=1
LoadDefaultTemplates=0
AlternateSignatureAlgorithm=0
'@ | Set-Content -Path C:\Windows\CAPolicy.inf -Encoding ascii

# 2. Rôle et configuration, génère la demande C:\SubCA.req
Install-WindowsFeature ADCS-Cert-Authority -IncludeManagementTools
Install-AdcsCertificationAuthority `
  -CAType EnterpriseSubordinateCA `
  -CACommonName "NeoLink Issuing CA" `
  -CryptoProviderName "RSA#Microsoft Software Key Storage Provider" `
  -KeyLength 4096 `
  -HashAlgorithmName SHA256 `
  -OutputCertRequestFile C:\SubCA.req `
  -Force

# 3. Vérifier la demande puis la copier sur le disque TRANSFERT
certutil -dump C:\SubCA.req | findstr /i "CN= Length Algorithm"
Copy-Item C:\SubCA.req E:\
