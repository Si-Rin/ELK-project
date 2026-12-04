[English](README.md) | [Français](README.fr.md)

# Laboratoire d'attaque / défense — TP de cybersécurité

> ⚠️ **Projet pédagogique réalisé dans le cadre d'un TP de cybersécurité — environnement isolé, à des fins d'apprentissage uniquement.**
>
> Les outils et cibles volontairement vulnérables de ce dépôt ne doivent être lancés que dans le réseau Docker du laboratoire. Ne dirigez jamais ces outils vers un système que vous ne possédez pas ou pour lequel vous n'avez pas d'autorisation écrite.

## 1. Objectif

Ce projet reproduit, avec Docker, un petit réseau d'entreprise segmenté afin d'étudier le cycle complet **attaque → détection → réaction → analyse des journaux** :

1. un conteneur **attaquant** (Kali Linux) réalise de la reconnaissance et des requêtes HTTP vers les cibles ;
2. un **pare-feu** (Ubuntu + iptables) est le seul point de passage entre l'attaquant et la zone cible ;
3. il surveille les journaux d'accès du serveur web et **bloque automatiquement** une adresse trop bavarde ;
4. la chaîne **ELK** (Elasticsearch, Logstash, Kibana) centralise les journaux nginx et pare-feu pour les analyser (voir le TP3).

## 2. Architecture

```
            attacker_net 172.21.0.0/24                 dmz 172.20.0.0/24
 ┌──────────────────┐       ┌─────────────────────┐       ┌────────────────────────┐
 │ attacker_node    │       │ firewall_node       │       │ web_server (nginx)     │
 │ Kali  .21.10     ├──────►│ .21.2  ◄─► .20.2    ├──────►│ .20.10                 │
 └──────────────────┘       │ iptables + rsyslog  │       │ metasploitable .20.11  │
                            │ watch_and_block.sh  │       │ elasticsearch  .20.20  │
                            └─────────┬───────────┘       │ logstash       .20.21  │
                                      │ lit access.log    │ kibana         .20.22  │
                                      ▼                   └────────────────────────┘
                              ./nginx/logs  ──────────────►  Logstash ► Elasticsearch ► Kibana
                              ./firewall/logs ────────────►
```

| Service | Image / build | Rôle | Réseau(x) |
|---|---|---|---|
| `attacker` | `kalilinux/kali-rolling` (hping3, nmap, metasploit, curl, netcat…) | Poste de l'attaquant, ne voit que le pare-feu | `attacker_net` |
| `firewall` | `ubuntu` + iptables, rsyslog, gawk | Routeur filtrant + blocage automatique | `attacker_net` et `dmz` |
| `nginx` | `nginx` + iproute2 | Cible web, journaux JSON | `dmz` |
| `metasploitable` | `tleemcjr/metasploitable2` | Cible volontairement vulnérable (vsftpd, etc.) | `dmz` |
| `elasticsearch`, `logstash`, `kibana` | Elastic Stack 8.15.0 | Collecte et visualisation des journaux | `dmz` |

## 3. Logique de fonctionnement

### 3.1 Isolation réseau par routage
Au démarrage, `attacker/entrypoint.sh` ajoute une route vers `172.20.0.0/24` **via le pare-feu** (`172.21.0.2`). `nginx/entrypoint.sh` fait l'inverse pour revenir vers `172.21.0.0/24` via `172.20.0.2`. Le pare-feu active `net.ipv4.ip_forward`. L'attaquant n'a donc aucune interface dans la DMZ : tout passe par le pare-feu.

### 3.2 Règles iptables (`firewall/entrypoint.sh`)
- politique `FORWARD DROP` (tout est refusé par défaut) ;
- autorisation du trafic de retour (`ESTABLISHED,RELATED`) ;
- autorisation de `attacker_net` vers `web_server` sur le **port 80 uniquement** ;
- autorisation de `attacker_net` vers `metasploitable` sur tous les ports (pour les scans) ;
- tout le reste est journalisé avec le préfixe `FW-DROP:` puis rejeté.

### 3.3 Blocage automatique (`firewall/watch_and_block.sh`)
Le script lit en continu `access.log` de nginx (monté en lecture seule) :
1. il extrait `remote_addr` de chaque ligne JSON ;
2. il enregistre `timestamp + IP` et compte les requêtes de cette IP sur une fenêtre glissante ;
3. à partir de **10 requêtes en 10 secondes**, il insère `iptables -I FORWARD -s <IP> -j DROP` et écrit une ligne `BLOCKED-IP: SRC=… ACTION=DROP REASON=rate-limit-exceeded COUNT=…` dans `firewall/logs/firewall.log`.

Seuil et fenêtre sont des variables en tête de script (`THRESHOLD`, `WINDOW`). C'est la version pédagogique de la règle de seuil discutée en Q14 du TP3.

### 3.4 Collecte et analyse (`logstash.conf`)
- **nginx** : lecture de `access.log` (codec JSON, format `json_combined` défini dans `nginx/conf/default.conf`), conversion de `time_local` en `@timestamp`, typage de `status`, `body_bytes_sent` et `request_time`. Index `nginx-logs-AAAA.MM.JJ`.
- **pare-feu** : lecture de `/var/log/firewall/*.log`, extraction par Grok de `src_ip`, `action`, `reason` et `count`. Index `firewall-logs-AAAA.MM.JJ`.
- Kibana (http://localhost:5601) permet de créer des vues de données sur ces deux motifs.

## 4. Utilisation

Prérequis : Docker et Docker Compose, environ 2 Go de RAM libres.

```bash
docker compose up -d --build        # démarre le laboratoire
docker compose ps                   # vérifie les services
docker exec -it attacker_node bash  # ouvre le poste attaquant
```

Exemple bénin pour observer la réaction du pare-feu, depuis `attacker_node` :

```bash
curl -s http://172.20.0.10/                    # requête normale → 200
curl -s http://172.20.0.10/page-inexistante    # → 404, visible dans Kibana
for i in $(seq 1 12); do curl -s -o /dev/null http://172.20.0.10/; done
# ≥ 10 requêtes en 10 s : l'IP 172.21.0.10 est bloquée ; voir firewall/logs/firewall.log
```

Pour réinitialiser le blocage : `docker compose restart firewall`. Arrêt complet : `docker compose down` (ajouter `-v` pour supprimer les données Elasticsearch).

## 5. Arborescence

```
.
├── docker-compose.yml        # laboratoire principal
├── logstash.conf             # pipeline nginx + pare-feu
├── attacker/                 # image Kali + entrypoint (route via le pare-feu)
│   └── data/                 # résultats d'exemples (nmap, curl, msfdb…)
├── nginx/                    # image, config JSON des logs, journaux générés
└── firewall/                 # iptables, watch_and_block.sh, rsyslog, journaux
```

## 6. Audit de sécurité du dépôt

| Contrôle | Résultat |
|---|---|
| Mots de passe, jetons, clés API, clés privées dans `docker-compose.yml`, Dockerfiles, scripts, `logstash.conf` | **Aucun trouvé** (recherche de `password`, `secret`, `token`, `key`, `auth`, `BEGIN … PRIVATE KEY`, formats AKIA/ghp_/xox…). Aucun placeholder n'a donc été nécessaire. |
| Fichiers `.env` ou fichiers cachés | Aucun |
| Adresses e-mail | Aucune |
| Adresses IP | Uniquement des plages privées (172.16–21.x.x, 127.0.0.1) |
| Journaux et résultats d'exemple | Données de laboratoire uniquement ; contiennent des adresses MAC de conteneurs et la version du noyau WSL2 de l'hôte (informations mineures) |

### Points d'attention (non bloquants, comportement inchangé)
- **Sécurité Elastic désactivée** (`xpack.security.enabled=false`) et Elasticsearch publié sur `9200:9200` : acceptable en laboratoire isolé, à ne jamais exposer. Pour limiter l'accès à la machine locale, remplacer par `"127.0.0.1:9200:9200"`.
- Si vous activez un jour l'authentification, ne mettez **pas** le mot de passe dans le compose : utilisez un fichier `.env` non versionné, par exemple `ELASTIC_PASSWORD=<À_DÉFINIR>`, référencé par `${ELASTIC_PASSWORD}`, et ajoutez `.env` au `.gitignore`.
- Images `:latest` (nginx, Ubuntu) et capacités élevées (`NET_ADMIN`, `NET_RAW`, `SYS_ADMIN`) : pratiques pour un TP, mais à épingler et à restreindre hors laboratoire.
- `compose.tp1.yml` publie les ports 22, 80 et 4444 sur l'hôte.

## 7. Limites connues

- Le blocage est basé sur un seuil simple : une adresse partagée (NAT) légitime pourrait être bloquée à tort (faux positif). 
- La liste `/tmp/blocked_ips.txt` n'est pas persistante.

## 8. Cadre d'utilisation

Ce dépôt est destiné à l'apprentissage et à l'analyse défensive de journaux.
