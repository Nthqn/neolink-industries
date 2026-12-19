# NeoLink, politique de mots de passe (Default Domain Policy + PSO admins, Livrable 1)
# A lancer sur SRV-ADMIN, compte adm0-nlallier.
# Ne s'applique qu'au prochain changement de mot de passe : les mots de passe actuels restent valides.

Import-Module ActiveDirectory
$Domain = "neolink.internal"
$PDC = "SRV-DC-01.neolink.internal"   # meme DC pour toutes les commandes (evite le decalage de replication)

# Default Domain Policy : 12 caracteres, historique 24, verrouillage a 5 echecs
Set-ADDefaultDomainPasswordPolicy -Identity $Domain -Server $PDC `
    -MinPasswordLength 12 -PasswordHistoryCount 24 -ComplexityEnabled $true -ReversibleEncryptionEnabled $false `
    -LockoutThreshold 5 -LockoutDuration "00:15:00" -LockoutObservationWindow "00:15:00"

# PSO plus stricte pour les comptes d'administration
New-ADFineGrainedPasswordPolicy -Name "PSO_Admins" -Precedence 10 -Server $PDC `
    -MinPasswordLength 16 -PasswordHistoryCount 24 -ComplexityEnabled $true -ReversibleEncryptionEnabled $false `
    -MinPasswordAge "1.00:00:00" -MaxPasswordAge "90.00:00:00" `
    -LockoutThreshold 3 -LockoutDuration "00:30:00" -LockoutObservationWindow "00:30:00" `
    -ProtectedFromAccidentalDeletion $true
Add-ADFineGrainedPasswordPolicySubject -Server $PDC -Identity "PSO_Admins" -Subjects "Domain Admins","GG_ADM_T1_Serveurs","GG_ADM_T2_Postes","GG_ADM_HelpDesk"

# Controle
Get-ADDefaultDomainPasswordPolicy | Select-Object MinPasswordLength, PasswordHistoryCount, LockoutThreshold, LockoutDuration
Get-ADUserResultantPasswordPolicy adm1-nlallier -Server $PDC | Select-Object Name, MinPasswordLength, LockoutThreshold
