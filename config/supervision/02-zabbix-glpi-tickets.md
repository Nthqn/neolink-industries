# Tickets GLPI automatiques depuis Zabbix

Objectif. Un problème Zabbix de gravité **High** ou **Disaster** ouvre un ticket dans GLPI. Le ticket reçoit un suivi quand le problème évolue, puis il est résolu automatiquement au retour à la normale.

Méthode. On utilise le média **GLPI** officiel de Zabbix 8.0 (webhook), testé par Zabbix avec GLPI 11.0. Pour GLPI 11, Zabbix recommande la nouvelle API (V2) avec une authentification OAuth2, plutôt que l'ancienne API REST. Source : [intégration GLPI de Zabbix](https://www.zabbix.com/integrations/glpi).

Chemin réseau. Le conteneur zabbix-server appelle `https://glpi.neolink.internal`, c'est-à-dire le proxy nginx du même hôte. Aucun pare-feu n'est traversé.

## 1. GLPI (https://glpi.neolink.internal, compte super-admin)

### 1.1 Activer l'API
Configuration > Générale > onglet **API**.
- Activer l'API : Oui.
- URL de l'API : laisser la valeur proposée (`https://glpi.neolink.internal/api.php`).
- Sauvegarder.

### 1.2 Client OAuth pour Zabbix
Configuration > **Clients OAuth** > Ajouter.
- Nom `Zabbix`.
- Types d'autorisation (grants) : **Password**.
- Portées (scopes) : **api**.
- Sauvegarder, puis noter l'**ID client** et le **secret client**. Le secret ne s'affiche qu'une fois.

### 1.3 Profil limité
Administration > Profils > Ajouter `Zabbix-API`, interface **Standard**.
- Onglet Assistance. Tickets : Voir tous, Créer, Mettre à jour. Suivis : Ajouter (demandeur). Rien d'autre.
- Aucun droit sur l'administration, l'inventaire ou la configuration.

### 1.4 Compte de service local
Administration > Utilisateurs > Ajouter.
- Identifiant `zabbix-api`, mot de passe aléatoire de 32 caractères (coffre-fort), authentification **base interne GLPI**. Ce n'est pas un compte AD : les tickets restent créés même si l'annuaire est indisponible.
- Habilitation : profil `Zabbix-API`, entité racine, récursif.
- Retirer le profil Self-Service ajouté par défaut s'il apparaît.

### 1.5 Catégorie de ticket (optionnel)
Configuration > Intitulés > Catégories ITIL > Ajouter `Supervision`. Une règle métier (Administration > Règles > Règles métier pour les tickets) pourra l'affecter aux tickets dont le demandeur est `zabbix-api`.

## 2. SRV-DOCKER, confiance TLS du conteneur zabbix-server

Le webhook vérifie le certificat de GLPI. Le conteneur doit donc connaître l'AC NeoLink, comme zabbix-web pour LDAPS.

Dans `/opt/docker/compose.yaml`, section `zabbix-server`, ajouter dans `volumes:` :
```yaml
      - /etc/ssl/certs/ca-certificates.crt:/etc/ssl/certs/ca-certificates.crt:ro   # AC NeoLink (webhook GLPI)
```
```bash
cd /opt/docker
sudo docker compose config -q && sudo docker compose up -d zabbix-server
sudo docker compose exec zabbix-server sh -c 'grep -c "BEGIN CERT" /etc/ssl/certs/ca-certificates.crt; getent hosts glpi.neolink.internal'
```
Attendu : un nombre de certificats, et 10.1.10.40 pour glpi.neolink.internal.

## 3. Zabbix (https://zabbix.neolink.internal, adm1)

### 3.1 Média GLPI
Alerts > Media types. Chercher **GLPI**. S'il n'apparaît pas, l'importer : bouton Import, fichier `media_glpi.yaml` téléchargé depuis le dépôt Zabbix (`templates/media/glpi/`, branche 8.0).

Ouvrir le média, renseigner :

| Paramètre | Valeur |
|---|---|
| glpi_url | `https://glpi.neolink.internal` (sans chemin) |
| glpi_legacy_api | `false` |
| glpi_client_id | ID client du §1.2 |
| glpi_client_secret | secret client du §1.2 |
| glpi_username | `zabbix-api` |
| glpi_password | mot de passe du §1.4 |

Laisser les correspondances gravité vers urgence par défaut. Cocher **Enabled**, puis Update.

Vérifier que la macro globale `{$ZABBIX.URL}` vaut `https://zabbix.neolink.internal` (procédure 01). Elle sert au lien vers le problème dans le ticket.

### 3.2 Utilisateur destinataire
Users > Users > Create user.
- Username `glpi-tickets`, groupe **LDAP-IT** ou un groupe interne avec lecture sur tous les groupes d'hôtes, rôle **User role**. Mot de passe aléatoire, ce compte ne se connecte jamais.
- Onglet Media > Add. Type **GLPI**, Send to `x` (champ obligatoire mais inutilisé), When active `1-7,00:00-24:00`, gravités **High** et **Disaster** seulement.

### 3.3 Action
Alerts > Actions > Trigger actions > Create action `Ticket GLPI si grave`.
- Conditions : Trigger severity **is greater than or equals High**.
- Operations : Send message, Send to users `glpi-tickets`, Send only to **GLPI**. Durée de l'étape par défaut, une seule étape.
- Recovery operations : Notify all involved. Le ticket reçoit un suivi et passe en résolu.
- Update operations : Notify all involved. Un acquittement dans Zabbix ajoute un suivi au ticket.
- Cocher « Pause operations for symptom problems », pour qu'une panne en cascade n'ouvre qu'un seul ticket.

## 4. Tests

1. **Test du média.** Alerts > Media types > GLPI > **Test**. Laisser les valeurs d'exemple, puis Test. Un ticket « test » doit apparaître dans GLPI. En cas d'erreur, le message affiché indique la cause : certificat, OAuth ou droits du profil.
2. **Test réel.** Éteindre SRV-FILES-02 (ou couper sa carte réseau dans VMware).
   - Après 3 minutes au plus : problème « Unavailable by ICMP ping » (High) dans Zabbix.
   - Quelques secondes plus tard : ticket dans GLPI, demandeur `zabbix-api`, avec le nom de l'hôte, la gravité et le lien vers Zabbix.
   - Rallumer SRV-FILES-02 : le problème se résout, et le ticket reçoit un suivi et passe en résolu.
3. **Contre-test.** Arrêter un service Windows automatique (gravité Average) : problème visible dans Zabbix, sans ticket.

Journal des envois : Reports > Action log, ou Monitoring > Problems > colonne Actions.

## 5. Dépannage

| Symptôme | Cause probable | Correction |
|---|---|---|
| `SSL certificate problem: unable to get local issuer certificate` | Le conteneur ne connaît pas l'AC NeoLink | §2, puis redémarrer zabbix-server |
| `Could not resolve host` | DNS du conteneur | `getent hosts` dans le conteneur. Au besoin, ajouter `extra_hosts: ["glpi.neolink.internal:10.1.10.40"]` au service zabbix-server |
| `invalid_client` ou `invalid_grant` | ID ou secret client faux, grant Password absent | §1.2 |
| `ERROR_RIGHT_MISSING` ou 403 | Droits du profil Zabbix-API | §1.3 |
