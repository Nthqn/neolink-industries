# NeoLink, comptes de service LDAP (svc-<application>, Livrable 1)
# A lancer sur SRV-ADMIN, compte adm0-nlallier.
# Lecture seule : aucun droit ajoute, la lecture de l'annuaire par Authenticated Users suffit.
# Les mots de passe sont affiches UNE fois : les noter dans le coffre (KeePass) avant de fermer la fenetre.

Import-Module ActiveDirectory
Add-Type -AssemblyName System.Web
$OU = "OU=Comptes Service,OU=NEOLINK,DC=neolink,DC=internal"
$Apps = @{ "svc-zabbix" = "Zabbix (SRV-DOCKER)"; "svc-glpi" = "GLPI (SRV-DOCKER)"; "svc-pfsense" = "pfSense SRV-FWL-1B" }

foreach ($name in $Apps.Keys) {
    do { $pwd = [System.Web.Security.Membership]::GeneratePassword(32, 4) } while ($pwd -match '[''"`$\\;&|<>]')   # evite les caracteres genants dans les fichiers de conf
    New-ADUser -Name $name -SamAccountName $name -UserPrincipalName "$name@neolink.internal" -Path $OU `
        -Description "Compte de liaison LDAPS, lecture seule, $($Apps[$name])" `
        -AccountPassword (ConvertTo-SecureString $pwd -AsPlainText -Force) `
        -Enabled $true -PasswordNeverExpires $true -CannotChangePassword $true
    [pscustomobject]@{ Compte = $name; DN = "CN=$name,$OU"; MotDePasse = $pwd }
}
