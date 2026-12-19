# Étape 6, signature de la Sub CA sur SRV-ROOTCA (disque TRANSFERT en E:)
Get-Date
# 1. Soumettre la demande, elle reste en attente (noter le RequestId)
certreq -submit -config "SRV-ROOTCA\NeoLink Root CA" E:\SubCA.req
# 2. Approuver la demande (remplacer 2 par le RequestId affiché)
certutil -resubmit 2
# 3. Récupérer le certificat signé
certreq -retrieve -config "SRV-ROOTCA\NeoLink Root CA" 2 E:\SubCA.crt
# 4. Vérifier
certutil -dump E:\SubCA.crt | findstr /i "CN= NotAfter http"
