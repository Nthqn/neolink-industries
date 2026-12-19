# 07 - Certificats émis par NeoLink Issuing CA qui expirent dans les 30 prochains jours
# SRV-ADMIN, compte adm0, tâche planifiée hebdomadaire.
param([int]$Jours = 30)

$certs = Invoke-Command -ComputerName SRV-SUBCA -ArgumentList $Jours -ScriptBlock {
    param($Jours)
    # Disposition=20 : émis et non révoqué ; now+30:00 = dans 30 jours
    certutil -view -restrict "Disposition=20,NotAfter>=now,NotAfter<=now+$($Jours):00" `
             -out "CommonName,CertificateTemplate,NotAfter" csv | ConvertFrom-Csv
}

if ($certs) { $certs | Select-Object * -ExcludeProperty PSComputerName, RunspaceId | Format-Table -AutoSize }
else        { Write-Output "Aucun certificat n'expire dans les $Jours jours." }
