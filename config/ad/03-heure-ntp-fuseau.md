# Heure du domaine : NTP externe sur le PDC, fuseau horaire, Debian

Principe : SRV-DC-01 (émulateur PDC) prend l'heure sur Internet. Tout le domaine suit la hiérarchie AD (DC-02, membres, postes). Les Debian interrogent les deux DC. NTP ne transporte que l'heure UTC : le fuseau est un réglage d'affichage, propre à chaque machine.

## 1. Pare-feu SRV-FWL-1B
Règle 23 du livrable : source `DCs`, destination « tout sauf RFC1918 », UDP 123 (et 53). Sur SRV-FWL-1A, la sortie NAT UDP 123 depuis le transit (règle 11).
Test depuis SRV-DC-01 :
```powershell
w32tm /stripchart /computer:0.fr.pool.ntp.org /samples:3 /dataonly
```
Trois lignes avec un décalage (« o:+0.00xs ») = le flux passe. « error: 0x800705B4 » = bloqué au pare-feu.

## 2. SRV-DC-01, source externe (console locale ou RDP, compte Tier 0)
```powershell
w32tm /config /manualpeerlist:"0.fr.pool.ntp.org,0x8 1.fr.pool.ntp.org,0x8 2.fr.pool.ntp.org,0x8" /syncfromflags:manual /reliable:yes /update
Restart-Service w32time
w32tm /resync /force
w32tm /query /source        # doit afficher un serveur pool.ntp.org, plus « Local CMOS Clock »
w32tm /query /status
```

## 3. SRV-DC-02, rester sur la hiérarchie
```powershell
w32tm /query /source        # doit afficher SRV-DC-01.neolink.internal
# Sinon :
w32tm /config /syncfromflags:domhier /reliable:no /update; Restart-Service w32time; w32tm /resync /force
```

## 4. Fuseau horaire Paris, machines Windows (depuis SRV-ADMIN)
Serveurs Tier 0 (DC, SUBCA, ADMIN), avec le compte admin du domaine :
```powershell
Invoke-Command -ComputerName SRV-DC-01, SRV-DC-02, SRV-SUBCA -ScriptBlock { Set-TimeZone -Id "Romance Standard Time"; (Get-TimeZone).Id }
Set-TimeZone -Id "Romance Standard Time"      # SRV-ADMIN lui-même
```
Postes (Tier 2), avec `adm2-nlallier` (les comptes Tier 0 y sont refusés) :
```powershell
Invoke-Command -ComputerName PC-CLIENT-01 -Credential NEOLINK\adm2-nlallier -ScriptBlock { Set-TimeZone -Id "Romance Standard Time"; Get-Date }
```
SRV-ROOTCA (hors ligne, à son prochain allumage) : `Set-TimeZone -Id "Romance Standard Time"` en console.

## 5. Debian (DHCP-01, DHCP-02, DOCKER)
Fichier drop-in (non écrasé par les mises à jour), pas de repli Internet.
```bash
systemctl is-active systemd-timesyncd || sudo apt install -y systemd-timesyncd
sudo mkdir -p /etc/systemd/timesyncd.conf.d
printf '[Time]\nNTP=10.1.10.1 10.1.10.2\nFallbackNTP=\n' | sudo tee /etc/systemd/timesyncd.conf.d/neolink.conf
sudo systemctl restart systemd-timesyncd
sudo timedatectl set-timezone Europe/Paris
timedatectl timesync-status | grep -E 'Server|Offset'
timedatectl | grep -E 'Local time|Time zone|synchronized'
```
