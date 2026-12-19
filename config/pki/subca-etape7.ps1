# Étape 7, mise en service de SRV-SUBCA (disque TRANSFERT en E:), compte admin du domaine
# a. Installer le certificat signé et démarrer
certutil -installcert E:\SubCA.crt
Start-Service CertSvc
Get-Service CertSvc

# b. Publication (fichiers générés en local et dans C:\pki, URL HTTP dans les certificats)
certutil -setreg CA\CRLPublicationURLs "65:C:\Windows\system32\CertSrv\CertEnroll\%3%8%9.crl\n65:C:\pki\%3%8%9.crl\n6:http://pki.neolink.internal/pki/%3%8%9.crl"
certutil -setreg CA\CACertPublicationURLs "1:C:\Windows\system32\CertSrv\CertEnroll\%1_%3%4.crt\n2:http://pki.neolink.internal/pki/%1_%3%4.crt"
# c. Durée max des certificats délivrés, 2 ans, et audit
certutil -setreg CA\ValidityPeriodUnits 2
certutil -setreg CA\ValidityPeriod "Years"
certutil -setreg CA\AuditFilter 127
auditpol /set /subcategory:"Certification Services" /success:enable /failure:enable
Restart-Service CertSvc
certutil -crl
# d. Copier le certificat de la Sub CA dans C:\pki
Copy-Item "C:\Windows\System32\CertSrv\CertEnroll\*.crt" C:\pki\
Get-ChildItem C:\pki
# e. Vérification complète de la chaîne et des URL
certutil "-ca.cert" C:\SubCA.cer
certutil -verify -urlfetch C:\SubCA.cer
