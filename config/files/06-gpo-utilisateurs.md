# GPO utilisateurs : P:, S:, redirection, verrouillage

## 1. Script (SRV-ADMIN, adm0)
`06-gpo-utilisateurs.ps1` : crée les 3 GPO, liaison OU=NEOLINK, filtrage GG_Tous_Utilisateurs (Authenticated Users en lecture seule), partie ordinateur désactivée, verrouillage 10 min dans U_Socle_Utilisateurs.

## 2. U_Socle_Utilisateurs : lecteur P: (GPMC)
Configuration utilisateur > Préférences > Paramètres Windows > Mappages de lecteurs > Nouveau > Lecteur mappé
- Action : Mettre à jour
- Emplacement : `\\neolink.internal\Partages\Commun`
- Reconnecter : coché, Libellé : `Commun`, Lettre : **P**

## 3. U_Lecteurs_Services : lecteur S: (GPMC)
Même chemin, un lecteur mappé par service, tous en lettre **S**, action Mettre à jour, Reconnecter coché.
Onglet Commun > **Ciblage au niveau de l'élément** > Nouvel élément > Groupe de sécurité > « L'utilisateur est membre du groupe ».

| Groupe | Emplacement | Libellé |
|---|---|---|
| NEOLINK\GG_Direction | `\\neolink.internal\Partages\Services\Direction` | Direction |
| NEOLINK\GG_RH | `\\neolink.internal\Partages\Services\Ressources_Humaines` | RH |
| NEOLINK\GG_Compta | `\\neolink.internal\Partages\Services\Comptabilite` | Comptabilité |
| NEOLINK\GG_Commerce | `\\neolink.internal\Partages\Services\Commerce` | Commerce |
| NEOLINK\GG_BE | `\\neolink.internal\Partages\Services\Bureau_Etudes` | Bureau d'études |
| NEOLINK\GG_ST | `\\neolink.internal\Partages\Services\Support_Technique` | Support technique |
| NEOLINK\GG_Atelier | `\\neolink.internal\Partages\Services\Atelier` | Atelier |
| NEOLINK\GG_IT | `\\neolink.internal\Partages\Services\Informatique` | Informatique |

Astuce : créer le premier, puis clic droit > Copier / Coller et modifier chemin, libellé et groupe.

## 4. U_Redirection_Dossiers (GPMC)
Configuration utilisateur > Stratégies > Paramètres Windows > Redirection de dossiers > **Documents** puis **Bureau** > Propriétés
- Paramètre : De base
- Emplacement : Créer un dossier pour chaque utilisateur sous le chemin racine
- Chemin racine : `\\neolink.internal\Partages\Utilisateurs` (donne `...\Utilisateurs\<login>\Documents` et `\Desktop`)
- Onglet Paramètres : **décocher** « Accorder à l'utilisateur des droits exclusifs », garder « Déplacer le contenu »
- Avertissement sur les anciens systèmes : Oui

Les droits racine posés en 02b (DL_Utilisateurs_Racine RX + création de dossier, CREATOR OWNER Modifier) permettent la création automatique du dossier.

## 5. Test (poste IT, compte utilisateur métier membre de GG_IT et GG_Tous_Utilisateurs)
```
gpupdate /force   (puis fermer et rouvrir la session, deux fois pour la redirection)
gpresult /r /scope:user
net use
```
Attendu : les 3 GPO appliquées, P: = Commun, S: = Informatique, Documents dans `\\neolink.internal\Partages\Utilisateurs\<login>\Documents`, verrouillage après 10 min.
