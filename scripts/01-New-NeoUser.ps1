# 01 - Arrivée de salariés à partir du CSV des RH (Prenom;Nom;Service;Fonction)
# SRV-ADMIN, compte adm0 (création de comptes dans l'OU NEOLINK). Exemple : .\01-New-NeoUser.ps1 -Csv .\arrivees-exemple.csv
param([Parameter(Mandatory)][string]$Csv)

$racine = "OU=NEOLINK,DC=neolink,DC=internal"
# Service du CSV = nom de l'OU ; groupe métier correspondant
$groupes = @{ 'Direction'='GG_Direction'; 'Ressources Humaines'='GG_RH'; 'Comptabilite'='GG_Compta'; 'Commerce'='GG_Commerce'
              'Bureau Etudes'='GG_BE'; 'Support Technique'='GG_ST'; 'Atelier'='GG_Atelier'; 'Informatique'='GG_IT' }

foreach ($p in Import-Csv $Csv -Delimiter ';' -Encoding UTF8) {
    if (-not $groupes[$p.Service]) { Write-Warning "Service inconnu : $($p.Service)"; continue }

    # Identifiant prenom.nom sans accent ni espace
    $sam = "$($p.Prenom).$($p.Nom)".ToLower().Normalize('FormD') -replace '\p{Mn}','' -replace '[^a-z.]',''
    if (Get-ADUser -Filter "SamAccountName -eq '$sam'") { Write-Warning "$sam existe déjà"; continue }

    # Mot de passe temporaire aléatoire, changement obligatoire à la première connexion
    $mdp = 'Nl-' + -join ((48..57) + (65..90) + (97..122) | Get-Random -Count 12 | ForEach-Object { [char]$_ })

    New-ADUser -Name "$($p.Prenom) $($p.Nom)" -GivenName $p.Prenom -Surname $p.Nom -SamAccountName $sam `
        -UserPrincipalName "$sam@neolink.internal" -Title $p.Fonction -Department $p.Service `
        -Path "OU=Utilisateurs,OU=$($p.Service),$racine" -Enabled $true -ChangePasswordAtLogon $true `
        -AccountPassword (ConvertTo-SecureString $mdp -AsPlainText -Force)
    Add-ADGroupMember $groupes[$p.Service] -Members $sam      # GG_Service est déjà membre de GG_Tous_Utilisateurs

    Write-Output "$sam créé dans $($p.Service), mot de passe temporaire : $mdp"
}
