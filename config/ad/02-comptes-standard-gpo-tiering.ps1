# 02-comptes-standard-gpo-tiering.ps1 : comptes standards IT + création et liaison des GPO de tiering
# SRV-ADMIN, PowerShell administrateur, console locale, compte administrateur du domaine.
# Les droits (User Rights Assignment, Restricted Groups) se règlent ensuite dans la GPMC : voir 02-gpo-tiering.md

Import-Module ActiveDirectory, GroupPolicy
$ErrorActionPreference = 'Stop'

$Domaine = (Get-ADDomain).DistinguishedName
$Racine  = "OU=NEOLINK,$Domaine"
$OuIT    = "OU=Utilisateurs,OU=Informatique,$Racine"
$Upn     = (Get-ADDomain).DNSRoot

# ---------- 1. Comptes standards de l'équipe IT ----------
$MdpTemp = Read-Host -AsSecureString "Mot de passe commun de la maquette"
foreach ($u in @(@{P='Admin';N='DEUX'}, @{P='Admin';N='TROIS'})) {
    $sam = "$($u.P).$($u.N)".ToLower()
    if (-not (Get-ADUser -Filter "SamAccountName -eq '$sam'")) {
        New-ADUser -Name "$($u.P) $($u.N)" -SamAccountName $sam -UserPrincipalName "$sam@$Upn" `
            -GivenName $u.P -Surname $u.N -DisplayName "$($u.P) $($u.N)" -Department 'Informatique' `
            -Path $OuIT -AccountPassword $MdpTemp -ChangePasswordAtLogon $false -Enabled $true
        Write-Host "Créé : $sam" -ForegroundColor Green
    }
}
# Compte déjà créé par Nathan : on le range et on vérifie ses attributs
$n = Get-ADUser nathan.lallier
if ($n.DistinguishedName -notlike "*$OuIT") { Move-ADObject $n.DistinguishedName -TargetPath $OuIT; Write-Host "Déplacé : nathan.lallier" -ForegroundColor Green }
Set-ADUser nathan.lallier -Department 'Informatique'
Add-ADGroupMember GG_IT -Members nathan.lallier, admin.deux, admin.trois
# Un compte standard ne doit être membre d'aucun groupe d'administration
Get-ADPrincipalGroupMembership nathan.lallier | Select-Object -ExpandProperty Name

# ---------- 2. GPO de tiering (vides, réglées ensuite dans la GPMC) ----------
$Gpos = @{
    'C_Restriction_Tiers_Postes' = 'Postes des services : comptes Tier 0 et Tier 1 refusés, GG_ADM_T2_Postes admin local'
    'C_Serveurs_Socle'           = 'Serveurs Tier 1 : RDP réservé à GG_ADM_T1_Serveurs, Tier 0 refusé'
}
foreach ($g in $Gpos.Keys) {
    if (-not (Get-GPO -Name $g -ErrorAction SilentlyContinue)) {
        New-GPO -Name $g -Comment $Gpos[$g] | Out-Null
        Write-Host "GPO créée : $g" -ForegroundColor Green
    }
}
# Paramètres utilisateur inutiles dans ces GPO : on ne traite que la partie ordinateur
(Get-GPO C_Restriction_Tiers_Postes).GpoStatus = 'UserSettingsDisabled'
(Get-GPO C_Serveurs_Socle).GpoStatus           = 'UserSettingsDisabled'

# ---------- 3. Liaisons ----------
$Services = 'Direction','Ressources Humaines','Comptabilite','Commerce','Bureau Etudes','Support Technique','Atelier','Informatique'
foreach ($s in $Services) {
    $cible = "OU=Postes,OU=$s,$Racine"
    if (-not ((Get-GPInheritance -Target $cible).GpoLinks | Where-Object DisplayName -eq 'C_Restriction_Tiers_Postes')) {
        New-GPLink -Name C_Restriction_Tiers_Postes -Target $cible | Out-Null
        Write-Host "Liée : C_Restriction_Tiers_Postes -> $cible" -ForegroundColor Green
    }
}
$cible = "OU=Tier 1,OU=Serveurs,$Racine"
if (-not ((Get-GPInheritance -Target $cible).GpoLinks | Where-Object DisplayName -eq 'C_Serveurs_Socle')) {
    New-GPLink -Name C_Serveurs_Socle -Target $cible | Out-Null
    Write-Host "Liée : C_Serveurs_Socle -> $cible" -ForegroundColor Green
}

# ---------- 4. Contrôle ----------
Get-ADUser -SearchBase $OuIT -Filter * | Select-Object SamAccountName, Enabled | Format-Table -AutoSize
foreach ($g in $Gpos.Keys) { "{0} : {1} liaison(s)" -f $g, ([xml](Get-GPOReport -Name $g -ReportType Xml)).GPO.LinksTo.Count }
