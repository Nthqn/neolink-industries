# 04 - Droits NTFS appliqués depuis la matrice sur SRV-FILES-01 (DFS-R recopie vers SRV-FILES-02)
# SRV-ADMIN, compte adm1. Ajouter -Test pour voir les commandes sans rien modifier.
param([string]$Matrice = "C:\Scripts\Matrice-NTFS.csv", [switch]$Test)

# M = modification héritée, RX = lecture héritée, T = traverse sur ce dossier seulement
$droits = @{ 'M' = '(OI)(CI)M'; 'RX' = '(OI)(CI)RX'; 'T' = '(RX)' }
$lignes = Import-Csv $Matrice -Delimiter ';'

Invoke-Command -ComputerName SRV-FILES-01 -ArgumentList $lignes, $droits, $Test.IsPresent -ScriptBlock {
    param($lignes, $droits, $test)
    foreach ($l in $lignes) {
        $dossier = "D:\Partages\$($l.Dossier)"
        $regle   = "NEOLINK\$($l.DL):$($droits[$l.Droit])"
        if ($test) { "icacls `"$dossier`" /grant:r $regle" }
        else       { icacls $dossier /grant:r $regle | Out-Null; "OK $dossier -> $($l.DL) ($($l.Droit))" }
    }
}
