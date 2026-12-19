# Réglages d'audit avancé dans GPMC

Chemin : Computer Configuration > Policies > Windows Settings > Security Settings > Advanced Audit Policy Configuration > Audit Policies.
S = Success, F = Failure.

## Dans les deux GPO
Security Settings > Local Policies > Security Options :
« Audit: Force audit policy subcategory settings (Windows Vista or later) to override audit policy category settings » = Enabled.

## C_DC_Audit_Avance (OU Domain Controllers)
| Catégorie | Sous-catégorie | Réglage |
| --- | --- | --- |
| Account Logon | Credential Validation | S + F |
| Account Logon | Kerberos Authentication Service | S + F |
| Account Logon | Kerberos Service Ticket Operations | S + F |
| Account Management | Computer Account Management | S |
| Account Management | Security Group Management | S |
| Account Management | User Account Management | S + F |
| Account Management | Other Account Management Events | S |
| DS Access | Directory Service Access | S + F |
| DS Access | Directory Service Changes | S |
| Logon/Logoff | Logon | S + F |
| Logon/Logoff | Logoff | S |
| Logon/Logoff | Account Lockout | F |
| Logon/Logoff | Special Logon | S |
| Policy Change | Audit Policy Change | S |
| Policy Change | Authentication Policy Change | S |
| Privilege Use | Sensitive Privilege Use | S + F |
| System | Security State Change | S |
| System | Security System Extension | S |
| System | System Integrity | S + F |

## C_Audit_Membres (OU NEOLINK, postes et serveurs)
| Catégorie | Sous-catégorie | Réglage |
| --- | --- | --- |
| Account Logon | Credential Validation | S + F |
| Account Management | Security Group Management | S |
| Account Management | User Account Management | S + F |
| Logon/Logoff | Logon | S + F |
| Logon/Logoff | Logoff | S |
| Logon/Logoff | Account Lockout | F |
| Logon/Logoff | Special Logon | S |
| Policy Change | Audit Policy Change | S |
| Policy Change | Authentication Policy Change | S |
| System | Security System Extension | S |
| System | System Integrity | S + F |

## Événements clés (alertes du Livrable 1)
- 4728, 4732, 4756 : ajout à un groupe global, local, universel (Security Group Management)
- 1102 : journal Sécurité effacé (toujours journalisé)
- 4624 / 4625 : ouverture de session réussie / échouée, 4740 : compte verrouillé
- 5136 : objet AD modifié (Directory Service Changes)

## Test
```powershell
gpupdate /force
auditpol /get /category:* | findstr /i "Security Group Management"
```
Sur un DC, via SRV-ADMIN :
```powershell
Invoke-Command -ComputerName SRV-DC-01 -ScriptBlock { gpupdate /force | Out-Null; auditpol /get /subcategory:"Directory Service Changes" }
```
Test d'alerte : ajouter puis retirer un compte de test d'un groupe GG_, puis chercher l'événement 4728 :
```powershell
Invoke-Command -ComputerName SRV-DC-01 -ScriptBlock { Get-WinEvent -FilterHashtable @{LogName='Security'; Id=4728} -MaxEvents 1 | Format-List TimeCreated, Message }
```
