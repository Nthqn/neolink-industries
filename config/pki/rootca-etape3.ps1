# SRV-ROOTCA, étape 3, publication et durées (PowerShell administrateur)
# CDP, CRL générée en local (1) + URL HTTP inscrite dans les certificats émis (2)
certutil -setreg CA\CRLPublicationURLs "1:C:\Windows\system32\CertSrv\CertEnroll\%3%8%9.crl\n2:http://pki.neolink.internal/pki/%3%8%9.crl"
# AIA, certificat racine copié en local (1) + URL HTTP inscrite dans les certificats émis (2)
certutil -setreg CA\CACertPublicationURLs "1:C:\Windows\system32\CertSrv\CertEnroll\%1_%3%4.crt\n2:http://pki.neolink.internal/pki/%1_%3%4.crt"
# Durée max des certificats signés par la racine (Sub CA), 5 ans
certutil -setreg CA\ValidityPeriodUnits 5
certutil -setreg CA\ValidityPeriod "Years"
# CRL racine 1 an, pas de delta
certutil -setreg CA\CRLPeriodUnits 1
certutil -setreg CA\CRLPeriod "Years"
certutil -setreg CA\CRLDeltaPeriodUnits 0
# Audit de toutes les opérations de l'AC
certutil -setreg CA\AuditFilter 127
auditpol /set /subcategory:"Certification Services" /success:enable /failure:enable
# Application
Restart-Service CertSvc
certutil -crl
# Vérifications
certutil -getreg CA\CRLPublicationURLs
certutil -getreg CA\CACertPublicationURLs
certutil -getreg CA\ValidityPeriodUnits
certutil -getreg policy\RequestDisposition
Get-ChildItem C:\Windows\System32\CertSrv\CertEnroll\
