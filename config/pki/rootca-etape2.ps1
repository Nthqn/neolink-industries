# SRV-ROOTCA, étape 2 (PowerShell administrateur, Server Core)
# 0. Vérifier nom, groupe de travail et heure
hostname
(Get-CimInstance Win32_ComputerSystem).Domain
Get-Date

# 1. CAPolicy.inf dans C:\Windows (ANSI)
@'
[Version]
Signature="$Windows NT$"

[Certsrv_Server]
RenewalKeyLength=4096
RenewalValidityPeriod=Years
RenewalValidityPeriodUnits=10
CRLPeriod=Years
CRLPeriodUnits=1
CRLDeltaPeriod=Days
CRLDeltaPeriodUnits=0
LoadDefaultTemplates=0
AlternateSignatureAlgorithm=0

[CRLDistributionPoint]

[AuthorityInformationAccess]
'@ | Set-Content -Path C:\Windows\CAPolicy.inf -Encoding ascii
Get-Content C:\Windows\CAPolicy.inf

# 2. Rôle AD CS
Install-WindowsFeature ADCS-Cert-Authority -IncludeManagementTools

# 3. Configuration de l'AC racine autonome
Install-AdcsCertificationAuthority `
  -CAType StandaloneRootCA `
  -CACommonName "NeoLink Root CA" `
  -CADistinguishedNameSuffix "O=NeoLink,C=FR" `
  -CryptoProviderName "RSA#Microsoft Software Key Storage Provider" `
  -KeyLength 4096 `
  -HashAlgorithmName SHA256 `
  -ValidityPeriod Years `
  -ValidityPeriodUnits 10 `
  -Force

# 4. Vérification
Get-Service CertSvc
certutil "-ca.cert" C:\RootCA.cer
certutil -dump C:\RootCA.cer | findstr /i "Issuer Subject NotBefore NotAfter Algorithm Public"
