# SRV-FILES, étape 4a : FSRM (quotas, filtrage, purge Depot) + clichés VSS
# À lancer depuis SRV-ADMIN, session adm1. Idempotent (relançable).
# FSRM n'est pas répliqué par DFS-R : quotas et filtrages sont posés sur les DEUX serveurs.
# La purge du Depot ne tourne que sur SRV-FILES-01 (la suppression se réplique vers 02).

$serveurs = "SRV-FILES-01","SRV-FILES-02"

Invoke-Command -ComputerName $serveurs -ScriptBlock {
  Import-Module FileServerResourceManager
  $evtWarn = { param($txt) New-FsrmAction -Type Event -EventType Warning -Body $txt -RunLimitInterval 60 }

  # ---------- Quotas ----------
  $tq = @(
    @{ Name="NL_Utilisateur_5Go"; Size=5GB;  Soft=$false; Desc="Dossier personnel, limite stricte 5 Go" },
    @{ Name="NL_Service_20Go";    Size=20GB; Soft=$true;  Desc="Dossier de service, quota souple 20 Go" }
  )
  foreach ($q in $tq) {
    if (-not (Get-FsrmQuotaTemplate -Name $q.Name -ErrorAction SilentlyContinue)) {
      $seuil = New-FsrmQuotaThreshold -Percentage 85 -Action (& $evtWarn "Quota [Quota Path] : [Quota Used Percent] % utilisés ([Quota Used MB] Mo sur [Quota Limit MB] Mo).")
      $p = @{ Name=$q.Name; Size=$q.Size; Description=$q.Desc; Threshold=$seuil }
      if ($q.Soft) { $p.SoftLimit = $true }
      New-FsrmQuotaTemplate @p | Out-Null
    }
  }
  # Quota automatique : chaque nouveau dossier perso reçoit 5 Go
  if (-not (Get-FsrmAutoQuota -Path "D:\Partages\Utilisateurs" -ErrorAction SilentlyContinue)) {
    New-FsrmAutoQuota -Path "D:\Partages\Utilisateurs" -Template "NL_Utilisateur_5Go" | Out-Null
  }
  # Quota souple sur chaque dossier de service existant
  Get-ChildItem "D:\Partages\Services" -Directory | ForEach-Object {
    if (-not (Get-FsrmQuota -Path $_.FullName -ErrorAction SilentlyContinue)) {
      New-FsrmQuota -Path $_.FullName -Template "NL_Service_20Go" | Out-Null
    }
  }

  # ---------- Groupes de fichiers ----------
  $groupes = @{
    "NL_Executables" = @("*.exe","*.msi","*.bat","*.cmd","*.com","*.scr","*.vbs","*.vbe","*.js","*.jse","*.wsf","*.ps1","*.hta","*.cpl","*.pif")
    "NL_Ransomware"  = @("*.locky","*.zepto","*.odin","*.cerber","*.cerber3","*.wncry","*.wnry","*.wcry","*.crypt","*.crypted","*.encrypted","*.enc","*.lockbit","*.ryk","*.conti","*_readme.txt","*decrypt*instructions*","*how_to_decrypt*","*restore_files*")
    "NL_Multimedia"  = @("*.mp3","*.mp4","*.avi","*.mkv","*.mov","*.wmv","*.flac","*.wav","*.iso")
  }
  foreach ($g in $groupes.Keys) {
    if (Get-FsrmFileGroup -Name $g -ErrorAction SilentlyContinue) {
      Set-FsrmFileGroup -Name $g -IncludePattern $groupes[$g] | Out-Null
    } else {
      New-FsrmFileGroup -Name $g -IncludePattern $groupes[$g] | Out-Null
    }
  }

  # ---------- Modèles de filtrage ----------
  if (-not (Get-FsrmFileScreenTemplate -Name "NL_Blocage" -ErrorAction SilentlyContinue)) {
    New-FsrmFileScreenTemplate -Name "NL_Blocage" -Active -IncludeGroup @("NL_Executables","NL_Ransomware") `
      -Notification (& $evtWarn "Fichier bloqué : [Source Io Owner] a tenté d'enregistrer [Source File Path] (groupe [Violated File Group]).") | Out-Null
  }
  if (-not (Get-FsrmFileScreenTemplate -Name "NL_Surveillance" -ErrorAction SilentlyContinue)) {
    New-FsrmFileScreenTemplate -Name "NL_Surveillance" -IncludeGroup @("NL_Multimedia") `
      -Notification (New-FsrmAction -Type Event -EventType Information -Body "Fichier multimédia : [Source Io Owner] a enregistré [Source File Path]." -RunLimitInterval 60) | Out-Null
  }
  # Un seul filtrage par dossier, mais le filtrage d'un parent s'applique aussi aux sous-dossiers
  # qui ont leur propre filtrage (doc Microsoft IFsrmFileScreenManager::CreateFileScreen).
  # Blocage actif sur les 3 racines, surveillance passive sur leurs sous-dossiers de 1er niveau.
  foreach ($r in "Commun","Services","Utilisateurs") {
    $p = "D:\Partages\$r"
    if (-not (Get-FsrmFileScreen -Path $p -ErrorAction SilentlyContinue)) {
      New-FsrmFileScreen -Path $p -Template "NL_Blocage" | Out-Null
    }
  }
  Get-ChildItem "D:\Partages\Commun","D:\Partages\Services" -Directory | ForEach-Object {
    if (-not (Get-FsrmFileScreen -Path $_.FullName -ErrorAction SilentlyContinue)) {
      New-FsrmFileScreen -Path $_.FullName -Template "NL_Surveillance" | Out-Null
    }
  }
}

# ---------- Purge Commun\Depot > 30 jours (SRV-FILES-01 uniquement) ----------
Invoke-Command -ComputerName "SRV-FILES-01" -ScriptBlock {
  if (-not (Test-Path "D:\Expire\Depot")) { New-Item "D:\Expire\Depot" -ItemType Directory -Force | Out-Null }
  if (-not (Get-FsrmFileManagementJob -Name "NL_Purge_Depot" -ErrorAction SilentlyContinue)) {
    $task   = New-FsrmScheduledTask -Time (Get-Date "02:00") -Weekly @("Monday","Tuesday","Wednesday","Thursday","Friday","Saturday","Sunday")
    $action = New-FsrmFmjAction -Type Expiration -ExpirationFolder "D:\Expire\Depot"
    $cond   = New-FsrmFmjCondition -Property "File.DateLastModified" -Condition LessThan -Value "Date.Now" -DateOffset -30
    New-FsrmFileManagementJob -Name "NL_Purge_Depot" -Description "Déplace hors partage les fichiers du Depot non modifiés depuis 30 jours" `
      -Namespace @("D:\Partages\Commun\Depot") -Schedule $task -Action $action -Condition $cond | Out-Null
  }
}

# ---------- VSS : 10 % de D: réservés, clichés à 7 h et 12 h ----------
Invoke-Command -ComputerName $serveurs -ScriptBlock {
  vssadmin add shadowstorage /for=D: /on=D: /maxsize=10% 2>$null | Out-Null
  vssadmin resize shadowstorage /for=D: /on=D: /maxsize=10% | Out-Null
  if (-not (Get-ScheduledTask -TaskName "NL_Cliches_D" -ErrorAction SilentlyContinue)) {
    $act = New-ScheduledTaskAction -Execute "powershell.exe" `
      -Argument "-NoProfile -Command `"Invoke-CimMethod -ClassName Win32_ShadowCopy -MethodName Create -Arguments @{Volume='D:\'}`""
    $trg = @( (New-ScheduledTaskTrigger -Daily -At "07:00"), (New-ScheduledTaskTrigger -Daily -At "12:00") )
    $prc = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount -RunLevel Highest
    Register-ScheduledTask -TaskName "NL_Cliches_D" -Action $act -Trigger $trg -Principal $prc -Description "Clichés VSS de D: (7 h et 12 h)" | Out-Null
  }
}

# ---------- Contrôles ----------
Invoke-Command -ComputerName $serveurs -ScriptBlock {
  "=== $env:COMPUTERNAME ==="
  Get-FsrmAutoQuota | Select-Object Path, Template
  Get-FsrmQuota | Select-Object Path, Size, SoftLimit | Format-Table -AutoSize
  Get-FsrmFileScreen | Select-Object Path, Template, Active | Format-Table -AutoSize
  Get-FsrmFileManagementJob -ErrorAction SilentlyContinue | Select-Object Name, Namespace
  vssadmin list shadowstorage
  Get-ScheduledTask -TaskName "NL_Cliches_D" | Select-Object TaskName, State
}
