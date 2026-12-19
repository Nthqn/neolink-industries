# 01-ou-groupes-comptes.ps1 : OU, groupes et comptes d'administration NeoLink
# À lancer sur SRV-ADMIN, PowerShell administrateur, en console locale (pas Invoke-Command),
# avec le compte administrateur du domaine. Rejouable : ce qui existe déjà est ignoré.
# Référence : livrable 1 (arborescence des OU, comptes d'administration, groupes)

Import-Module ActiveDirectory
$ErrorActionPreference = 'Stop'

$Domaine = (Get-ADDomain).DistinguishedName          # DC=neolink,DC=internal
$Racine  = "OU=NEOLINK,$Domaine"
$UpnSuffixe = (Get-ADDomain).DNSRoot                  # neolink.internal

function New-NeoOU([string]$Nom, [string]$Parent, [string]$Description = '') {
    $dn = "OU=$Nom,$Parent"
    if (-not (Get-ADOrganizationalUnit -Filter "DistinguishedName -eq '$dn'" -ErrorAction SilentlyContinue)) {
        New-ADOrganizationalUnit -Name $Nom -Path $Parent -Description $Description -ProtectedFromAccidentalDeletion $true
        Write-Host "OU créée     : $dn" -ForegroundColor Green
    } else { Write-Host "OU existante : $dn" -ForegroundColor DarkGray }
    return $dn
}

function New-NeoGroup([string]$Nom, [string]$Scope, [string]$Description) {
    if (-not (Get-ADGroup -Filter "SamAccountName -eq '$Nom'" -ErrorAction SilentlyContinue)) {
        New-ADGroup -Name $Nom -SamAccountName $Nom -GroupScope $Scope -GroupCategory Security `
            -Path $script:OuGroupes -Description $Description
        Write-Host "Groupe créé     : $Nom" -ForegroundColor Green
    } else { Write-Host "Groupe existant : $Nom" -ForegroundColor DarkGray }
}

# ---------- 1. OU ----------
New-NeoOU 'NEOLINK' $Domaine 'Racine des objets NeoLink' | Out-Null
New-NeoOU 'Comptes Desactives'  $Racine 'Comptes des départs, désactivés' | Out-Null
New-NeoOU 'Comptes Service'     $Racine 'Comptes de service et gMSA' | Out-Null
$script:OuGroupes = New-NeoOU 'Groupes' $Racine 'Groupes de sécurité (AGDLP)'
New-NeoOU 'Ordinateurs a trier' $Racine 'Machines nouvellement jointes, à ranger' | Out-Null

$OuServeurs = New-NeoOU 'Serveurs' $Racine 'Serveurs membres'
New-NeoOU 'Tier 0' $OuServeurs 'Serveurs administrés en Tier 0 (PKI, rebond)' | Out-Null
New-NeoOU 'Tier 1' $OuServeurs 'Serveurs membres Tier 1' | Out-Null

$OuAdmin = New-NeoOU 'Administration' $Racine 'Comptes privilégiés par tier'
foreach ($t in 0..2) { New-NeoOU "Tier $t" $OuAdmin "Comptes d'administration Tier $t" | Out-Null }

$Services = 'Direction','Ressources Humaines','Comptabilite','Commerce','Bureau Etudes','Support Technique','Atelier','Informatique'
foreach ($s in $Services) {
    $ou = New-NeoOU $s $Racine "Service $s"
    New-NeoOU 'Utilisateurs' $ou "Utilisateurs $s" | Out-Null
    New-NeoOU 'Postes'       $ou "Postes $s" | Out-Null
}

# ---------- 2. Groupes ----------
$GG = @{
    'GG_Direction' = 'Direction'; 'GG_RH' = 'Ressources Humaines'; 'GG_Compta' = 'Comptabilité'
    'GG_Commerce' = 'Commerce'; 'GG_BE' = "Bureau d'études"; 'GG_ST' = 'Support technique'
    'GG_Atelier' = 'Atelier'; 'GG_IT' = 'Informatique'
}
foreach ($g in $GG.Keys) { New-NeoGroup $g Global "Utilisateurs du service $($GG[$g])" }
New-NeoGroup 'GG_Tous_Utilisateurs'      Global 'Tous les comptes utilisateurs métier, hors administration'
New-NeoGroup 'GG_ADM_T1_Serveurs'        Global 'Comptes Tier 1 : admin local des serveurs, LAPS serveurs, ACL des partages'
New-NeoGroup 'GG_ADM_T2_Postes'          Global 'Comptes Tier 2 : admin local des postes, LAPS postes'
New-NeoGroup 'GG_ADM_HelpDesk'           Global 'Support Tier 2 : réinitialisation des mots de passe'
New-NeoGroup 'GG_RODC_Atelier_Autorises' Global 'Comptes et postes mis en cache sur SRV-DC-03'

# Les 8 GG_<Service> sont membres de GG_Tous_Utilisateurs (comptes métier, jamais les comptes admin)
Add-ADGroupMember GG_Tous_Utilisateurs -Members @($GG.Keys)

# ---------- 3. Comptes d'administration ----------
$Admins = @(
    @{ Prenom = 'Nathan'; Nom = 'LALLIER' }
    @{ Prenom = 'Admin';  Nom = 'DEUX' }
    @{ Prenom = 'Admin';  Nom = 'TROIS' }
)
$TierGroupe = @{ 0 = 'Domain Admins'; 1 = 'GG_ADM_T1_Serveurs'; 2 = 'GG_ADM_T2_Postes' }
$MdpTemp = Read-Host -AsSecureString "Mot de passe commun de la maquette (comptes admX-pnom)"

foreach ($a in $Admins) {
    $pnom = ($a.Prenom.Substring(0,1) + $a.Nom).ToLower()
    foreach ($t in 0..2) {
        $sam = "adm$t-$pnom"
        if (Get-ADUser -Filter "SamAccountName -eq '$sam'" -ErrorAction SilentlyContinue) {
            Write-Host "Compte existant : $sam" -ForegroundColor DarkGray; continue
        }
        New-ADUser -Name $sam -SamAccountName $sam -UserPrincipalName "$sam@$UpnSuffixe" `
            -GivenName $a.Prenom -Surname $a.Nom -DisplayName "$($a.Prenom) $($a.Nom) (admin Tier $t)" `
            -Description "Compte d'administration Tier $t" -Path "OU=Tier $t,$OuAdmin" `
            -AccountPassword $MdpTemp -ChangePasswordAtLogon $false -Enabled $true `
            -AccountNotDelegated $true
        Add-ADGroupMember $TierGroupe[$t] -Members $sam
        if ($t -eq 0) { Add-ADGroupMember 'Protected Users' -Members $sam }
        Write-Host "Compte créé : $sam -> $($TierGroupe[$t])" -ForegroundColor Green
    }
}

# ---------- 4. Ranger les ordinateurs existants ----------
$Placement = @{
    'SRV-SUBCA'     = "OU=Tier 0,$OuServeurs"
    'SRV-ADMIN'     = "OU=Tier 0,$OuServeurs"
    'PC-CLIENT-01'  = "OU=Postes,OU=Informatique,$Racine"
}
foreach ($pc in $Placement.Keys) {
    $c = Get-ADComputer -Filter "Name -eq '$pc'" -ErrorAction SilentlyContinue
    if ($c) { Move-ADObject $c.DistinguishedName -TargetPath $Placement[$pc]; Write-Host "Déplacé : $pc -> $($Placement[$pc])" -ForegroundColor Green }
    else    { Write-Host "Absent de l'AD : $pc" -ForegroundColor Yellow }
}

# ---------- 5. Nouveaux ordinateurs vers « Ordinateurs a trier » ----------
# redircmp est fourni avec les outils AD DS. S'il manque sur SRV-ADMIN, lancer cette ligne sur SRV-DC-01.
redircmp "OU=Ordinateurs a trier,$Racine"
(Get-ADDomain).ComputersContainer

# ---------- 6. Contrôle ----------
Get-ADOrganizationalUnit -SearchBase $Racine -Filter * | Sort-Object DistinguishedName | Select-Object -ExpandProperty DistinguishedName
Get-ADUser -SearchBase $OuAdmin -Filter * | Select-Object SamAccountName, Enabled, DistinguishedName | Format-Table -AutoSize
Get-ADGroupMember 'Protected Users' | Select-Object SamAccountName
