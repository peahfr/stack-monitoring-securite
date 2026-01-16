# 🛡️ Security Monitoring Stack

Stack complète de monitoring cybersécurité pour infrastructures Linux : surveillance des CVEs, gestion des patchs et métriques système en temps réel.

![Vulnx Dashboard](screenshots/vulnx-dashboard.png)
![PatchMon Dashboard](screenshots/patchmon-dashboard.png)
![Infrastructure Dashboard](screenshots/infra-dashboard.png)

## 📋 Table des matières

- [Présentation](#-présentation)
- [Architecture](#-architecture)
- [Prérequis](#-prérequis)
- [Installation](#-installation)
  - [1. Prometheus & Node Exporter](#1-prometheus--node-exporter)
  - [2. Grafana](#2-grafana)
  - [3. Vulnx](#3-vulnx)
  - [4. PatchMon](#4-patchmon)
- [Configuration](#-configuration)
- [Dashboards Grafana](#-dashboards-grafana)
- [Automatisation](#-automatisation)
- [Troubleshooting](#-troubleshooting)
- [Ressources](#-ressources)

---

## 🎯 Présentation

Cette stack permet de :

| Composant | Fonction |
|-----------|----------|
| **Vulnx** | Agrégation et filtrage des CVEs depuis le NVD (National Vulnerability Database) |
| **PatchMon** | Surveillance centralisée des mises à jour sur vos serveurs Linux |
| **Grafana** | Visualisation et dashboards temps réel |
| **Prometheus** | Collecte et stockage des métriques système |
| **Node Exporter** | Export des métriques système (CPU, RAM, Disque, Services) |

### Pourquoi cette stack ?

- ✅ **100% Open Source**
- ✅ **Gestion proactive** des vulnérabilités (vs réactive)
- ✅ **Priorisation intelligente** : KEV (CISA), PoC disponibles, score CVSS
- ✅ **Vue centralisée** de l'état de sécurité de votre infrastructure

---

## 🏗️ Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                    SERVEUR MONITORING                           │
│                                                                 │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────────────────┐ │
│  │   Grafana   │  │ Prometheus  │  │      Node Exporter      │ │
│  │   :3000     │◄─│   :9090     │◄─│         :9100           │ │
│  └─────────────┘  └─────────────┘  └─────────────────────────┘ │
│         │                                                       │
│         ▼                                                       │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────────────────┐ │
│  │    Loki     │  │   Vulnx     │  │       PatchMon          │ │
│  │   :3100     │◄─│   :8888     │  │ Nginx:3100 Backend:3101 │ │
│  └─────────────┘  └─────────────┘  └─────────────────────────┘ │
│                                              │                  │
└──────────────────────────────────────────────│──────────────────┘
                                               │
                    ┌──────────────────────────┼──────────────────────────┐
                    │                          │                          │
                    ▼                          ▼                          ▼
            ┌──────────────┐          ┌──────────────┐          ┌──────────────┐
            │   Server 1   │          │   Server 2   │          │   Server N   │
            │ patchmon-agent│          │ patchmon-agent│          │ patchmon-agent│
            └──────────────┘          └──────────────┘          └──────────────┘
```

---

## 📦 Prérequis

### Serveur Monitoring

| Ressource | Minimum | Recommandé |
|-----------|---------|------------|
| **OS** | Ubuntu 22.04+ / Debian 12+ | Ubuntu 24.04 LTS |
| **CPU** | 2 vCPU | 4 vCPU |
| **RAM** | 4 GB | 8 GB |
| **Disque** | 50 GB | 100 GB |

### Ports à ouvrir

| Port | Service | Direction |
|------|---------|-----------|
| 3000 | Grafana | Inbound |
| 3100 | PatchMon (Nginx) | Inbound |
| 8888 | Vulnx HTTP | Inbound (optionnel) |
| 9090 | Prometheus | Localhost only |
| 9100 | Node Exporter | Localhost only |

---

## 🚀 Installation

### 1. Prometheus & Node Exporter

#### Node Exporter

```bash
# Télécharger Node Exporter
cd /tmp
wget https://github.com/prometheus/node_exporter/releases/download/v1.7.0/node_exporter-1.7.0.linux-amd64.tar.gz
tar xzf node_exporter-1.7.0.linux-amd64.tar.gz
sudo mv node_exporter-1.7.0.linux-amd64/node_exporter /usr/local/bin/
rm -rf node_exporter-1.7.0.linux-amd64*

# Créer le service systemd
sudo tee /etc/systemd/system/node_exporter.service << 'EOF'
[Unit]
Description=Node Exporter
After=network.target

[Service]
Type=simple
ExecStart=/usr/local/bin/node_exporter --collector.systemd --collector.processes
Restart=always

[Install]
WantedBy=multi-user.target
EOF

# Activer et démarrer
sudo systemctl daemon-reload
sudo systemctl enable --now node_exporter

# Vérifier
curl -s http://localhost:9100/metrics | head -5
```

#### Prometheus

```bash
# Télécharger Prometheus
cd /tmp
wget https://github.com/prometheus/prometheus/releases/download/v2.48.0/prometheus-2.48.0.linux-amd64.tar.gz
tar xzf prometheus-2.48.0.linux-amd64.tar.gz
sudo mv prometheus-2.48.0.linux-amd64 /opt/prometheus
rm -f prometheus-2.48.0.linux-amd64.tar.gz

# Configurer Prometheus
sudo tee /opt/prometheus/prometheus.yml << 'EOF'
global:
  scrape_interval: 15s

scrape_configs:
  - job_name: 'prometheus'
    static_configs:
      - targets: ['localhost:9090']

  - job_name: 'node_exporter'
    static_configs:
      - targets: ['localhost:9100']
        labels:
          instance: 'VOTRE_HOSTNAME'  # ⚠️ À modifier
EOF

# Créer le service systemd
sudo tee /etc/systemd/system/prometheus.service << 'EOF'
[Unit]
Description=Prometheus
After=network.target

[Service]
Type=simple
ExecStart=/opt/prometheus/prometheus --config.file=/opt/prometheus/prometheus.yml --storage.tsdb.path=/opt/prometheus/data
Restart=always

[Install]
WantedBy=multi-user.target
EOF

# Activer et démarrer
sudo systemctl daemon-reload
sudo systemctl enable --now prometheus

# Vérifier les targets
curl -s http://localhost:9090/api/v1/targets | jq '.data.activeTargets[] | {job: .labels.job, health: .health}'
```

---

### 2. Grafana

```bash
# Ajouter le repository Grafana
sudo apt-get install -y apt-transport-https software-properties-common wget
sudo mkdir -p /etc/apt/keyrings/
wget -q -O - https://apt.grafana.com/gpg.key | gpg --dearmor | sudo tee /etc/apt/keyrings/grafana.gpg > /dev/null
echo "deb [signed-by=/etc/apt/keyrings/grafana.gpg] https://apt.grafana.com stable main" | sudo tee /etc/apt/sources.list.d/grafana.list

# Installer Grafana
sudo apt-get update
sudo apt-get install -y grafana

# Activer et démarrer
sudo systemctl enable --now grafana-server

# Accéder à l'interface
echo "Grafana disponible sur http://$(hostname -I | awk '{print $1}'):3000"
echo "Login par défaut : admin / admin"
```

#### Ajouter Prometheus comme datasource

1. Aller dans **Connections** → **Data Sources** → **Add data source**
2. Sélectionner **Prometheus**
3. URL : `http://localhost:9090`
4. Cliquer **Save & Test**

---

### 3. Vulnx

Vulnx (basé sur cvemap de ProjectDiscovery) permet de rechercher et filtrer les CVEs.

```bash
# Installer Go (si non présent)
sudo apt install -y golang-go
export PATH=$PATH:/usr/local/go/bin:~/go/bin

# Installer Vulnx/cvemap
go install github.com/projectdiscovery/cvemap/cmd/cvemap@latest

# Créer un alias (optionnel)
echo 'alias vulnx="cvemap"' >> ~/.bashrc
source ~/.bashrc

# Tester
cvemap -h
```

#### Configuration de l'API NVD (optionnel mais recommandé)

```bash
# Obtenir une clé API gratuite sur https://nvd.nist.gov/developers/request-an-api-key
mkdir -p ~/.config/cvemap
cat > ~/.config/cvemap/config.yaml << 'EOF'
nvd-api-key: VOTRE_CLE_API_NVD  # ⚠️ À modifier
EOF
```

#### Exemples de requêtes

```bash
# CVEs critiques pour Fortinet
cvemap -vendor fortinet -severity critical

# CVEs avec PoC disponible
cvemap -vendor microsoft -poc true

# CVEs dans le catalogue KEV (CISA)
cvemap -kev true -severity critical,high

# Export JSON pour Grafana
cvemap -vendor ubuntu -severity critical,high -json -o /var/log/vulnx/ubuntu-cves.json
```

#### Service HTTP pour Grafana (optionnel)

```bash
# Créer le répertoire de données
sudo mkdir -p /opt/vulnx/data
sudo chown $USER:$USER /opt/vulnx/data

# Script de collecte automatique
sudo tee /opt/vulnx/collect.sh << 'EOF'
#!/bin/bash
# ⚠️ Adapter les vendors à votre infrastructure
VENDORS=("fortinet" "ubuntu" "debian" "microsoft")
OUTPUT_DIR="/opt/vulnx/data"

for vendor in "${VENDORS[@]}"; do
    cvemap -vendor "$vendor" -severity critical,high -json -o "$OUTPUT_DIR/${vendor}-cves.json" 2>/dev/null
done

# Fusionner tous les fichiers
jq -s 'add' $OUTPUT_DIR/*-cves.json > $OUTPUT_DIR/all-cves.json
EOF

sudo chmod +x /opt/vulnx/collect.sh

# Service HTTP simple avec Python
sudo tee /etc/systemd/system/vulnx-http.service << 'EOF'
[Unit]
Description=Vulnx HTTP Server
After=network.target

[Service]
Type=simple
WorkingDirectory=/opt/vulnx/data
ExecStart=/usr/bin/python3 -m http.server 8888
Restart=always

[Install]
WantedBy=multi-user.target
EOF

sudo systemctl daemon-reload
sudo systemctl enable --now vulnx-http

# Cron pour mise à jour toutes les 6 heures
(crontab -l 2>/dev/null; echo "0 */6 * * * /opt/vulnx/collect.sh") | crontab -
```

---

### 4. PatchMon

PatchMon surveille les mises à jour disponibles sur vos serveurs Linux.

#### Installation du serveur

```bash
# Variables - ⚠️ À MODIFIER selon votre environnement
export PATCHMON_PORT=3100
export PATCHMON_BACKEND_PORT=3101
export PATCHMON_FQDN="votre-serveur.domaine.local"  # ou IP
export PATCHMON_PROTOCOL="http"  # ou https

# Installer les dépendances
sudo apt update
sudo apt install -y curl gnupg2 nginx

# Installer Node.js 20
curl -fsSL https://deb.nodesource.com/setup_20.x | sudo -E bash -
sudo apt install -y nodejs

# Installer PostgreSQL
sudo apt install -y postgresql postgresql-contrib

# Installer Redis
sudo apt install -y redis-server

# Créer l'utilisateur système
sudo useradd -r -s /bin/false patchmon

# Créer la base de données
sudo -u postgres psql << EOF
CREATE USER patchmon_user WITH PASSWORD 'VOTRE_MOT_DE_PASSE_DB';  -- ⚠️ À modifier
CREATE DATABASE patchmon_db OWNER patchmon_user;
GRANT ALL PRIVILEGES ON DATABASE patchmon_db TO patchmon_user;
EOF

# Configurer Redis avec mot de passe
REDIS_PASSWORD=$(openssl rand -base64 32)
sudo sed -i "s/# requirepass foobared/requirepass $REDIS_PASSWORD/" /etc/redis/redis.conf
sudo systemctl restart redis-server

# Télécharger PatchMon
cd /tmp
wget https://github.com/PatchMon/PatchMon/archive/refs/tags/v1.3.7.tar.gz
tar xzf v1.3.7.tar.gz
sudo mv PatchMon-1.3.7 /opt/patchmon
sudo chown -R patchmon:patchmon /opt/patchmon

# Installer les dépendances
cd /opt/patchmon
sudo npm install --omit=dev --no-audit --no-fund --ignore-scripts
cd backend && sudo npm install --omit=dev --no-audit --no-fund --ignore-scripts
cd ../frontend && sudo npm install --no-audit --no-fund --ignore-scripts
sudo npm run build

# Configurer le backend
sudo tee /opt/patchmon/backend/.env << EOF
NODE_ENV=production
PORT=$PATCHMON_BACKEND_PORT
DATABASE_URL=postgresql://patchmon_user:VOTRE_MOT_DE_PASSE_DB@localhost:5432/patchmon_db  # ⚠️ À modifier
REDIS_HOST=localhost
REDIS_PORT=6379
REDIS_PASSWORD=$REDIS_PASSWORD
JWT_SECRET=$(openssl rand -base64 64)
SERVER_URL=${PATCHMON_PROTOCOL}://${PATCHMON_FQDN}:${PATCHMON_PORT}
DISABLE_SOCIAL_STATS=true
EOF

# Appliquer les migrations
cd /opt/patchmon/backend
sudo npx prisma generate
sudo npx prisma migrate deploy

# Permissions
sudo chown -R patchmon:patchmon /opt/patchmon

# Service systemd
sudo tee /etc/systemd/system/patchmon.service << EOF
[Unit]
Description=PatchMon Server
After=network.target postgresql.service redis-server.service

[Service]
Type=simple
User=patchmon
WorkingDirectory=/opt/patchmon/backend
ExecStart=/usr/bin/node dist/main.js
Restart=always
Environment=NODE_ENV=production

[Install]
WantedBy=multi-user.target
EOF

# Configuration Nginx
sudo tee /etc/nginx/sites-available/patchmon << EOF
server {
    listen $PATCHMON_PORT;
    server_name _;

    # Frontend
    location / {
        root /opt/patchmon/frontend/dist;
        try_files \$uri \$uri/ /index.html;
    }

    # API Backend
    location /api {
        proxy_pass http://127.0.0.1:$PATCHMON_BACKEND_PORT;
        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
    }

    # WebSocket
    location /socket.io {
        proxy_pass http://127.0.0.1:$PATCHMON_BACKEND_PORT;
        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection "upgrade";
    }
}
EOF

sudo ln -sf /etc/nginx/sites-available/patchmon /etc/nginx/sites-enabled/
sudo nginx -t && sudo systemctl reload nginx

# Démarrer PatchMon
sudo systemctl daemon-reload
sudo systemctl enable --now patchmon

# Vérifier
curl -s http://localhost:$PATCHMON_BACKEND_PORT/health
```

#### Installation des agents

Sur chaque serveur à surveiller :

```bash
# Depuis l'interface PatchMon :
# 1. Aller dans Hosts → Add Host
# 2. Copier la commande d'installation générée
# 3. Exécuter sur le serveur cible :

curl -s http://VOTRE_SERVEUR:3100/api/v1/hosts/install \
  -H "X-API-ID: patchmon_XXXXXX" \
  -H "X-API-KEY: XXXXXXXX" | sudo sh

# Vérifier l'agent
patchmon-agent ping
patchmon-agent report
```

---

## ⚙️ Configuration

### Variables à personnaliser

Avant l'installation, modifiez ces valeurs selon votre environnement :

| Variable | Description | Exemple |
|----------|-------------|---------|
| `VOTRE_HOSTNAME` | Nom du serveur de monitoring | `srv-monitoring-01` |
| `VOTRE_MOT_DE_PASSE_DB` | Mot de passe PostgreSQL | Générer avec `openssl rand -base64 32` |
| `VOTRE_CLE_API_NVD` | Clé API NVD (optionnel) | Obtenir sur [nvd.nist.gov](https://nvd.nist.gov/developers/request-an-api-key) |
| `PATCHMON_FQDN` | FQDN ou IP du serveur | `192.168.1.100` ou `monitoring.local` |
| Vendors Vulnx | Technologies à surveiller | `fortinet`, `ubuntu`, `cisco`... |

---

## 📊 Dashboards Grafana

### Importer les dashboards

1. Aller dans **Dashboards** → **Import**
2. Cliquer **Upload JSON file**
3. Sélectionner le fichier depuis le dossier `dashboards/`
4. Choisir la datasource Prometheus
5. Cliquer **Import**

### Dashboards inclus

| Fichier | Description |
|---------|-------------|
| `infrastructure-monitoring.json` | CPU, RAM, Disque, Réseau, Services |
| `vulnx-cve-monitoring.json` | CVEs par sévérité, vendor, KEV, PoC |

Les fichiers JSON des dashboards sont disponibles dans le dossier [`dashboards/`](dashboards/).

---

## 🤖 Automatisation

### Cron de collecte CVE

```bash
# Éditer le crontab
crontab -e

# Ajouter (mise à jour toutes les 6 heures)
0 */6 * * * /opt/vulnx/collect.sh >> /var/log/vulnx-collect.log 2>&1
```

### Script d'alerte (exemple)

```bash
#!/bin/bash
# /opt/scripts/alert-critical-cve.sh
# Alerte si nouvelles CVEs critiques avec KEV

OUTPUT=$(cvemap -kev true -severity critical -json 2>/dev/null)
COUNT=$(echo "$OUTPUT" | jq 'length')

if [ "$COUNT" -gt 0 ]; then
    # Envoyer notification (adapter selon votre système)
    # Exemple avec webhook Discord/Slack/Teams
    curl -X POST -H "Content-Type: application/json" \
         -d "{\"content\": \"⚠️ $COUNT nouvelles CVEs critiques avec KEV détectées !\"}" \
         "VOTRE_WEBHOOK_URL"  # ⚠️ À modifier
fi
```

---

## 🔧 Troubleshooting

### Node Exporter ne remonte pas les métriques

```bash
# Vérifier le service
systemctl status node_exporter
journalctl -u node_exporter -f

# Tester manuellement
curl http://localhost:9100/metrics | head -20
```

### Prometheus ne scrappe pas les targets

```bash
# Vérifier la config
cat /opt/prometheus/prometheus.yml

# Vérifier les targets
curl -s http://localhost:9090/api/v1/targets | jq '.data.activeTargets[]'

# Redémarrer après modification
sudo systemctl restart prometheus
```

### PatchMon - Erreurs Redis timeout

```bash
# Symptôme : "Command timed out" dans les logs

# Solution 1 : Désactiver les stats sociales
echo "DISABLE_SOCIAL_STATS=true" | sudo tee -a /opt/patchmon/backend/.env
sudo systemctl restart patchmon

# Solution 2 : Flush Redis
REDIS_PASS=$(sudo grep REDIS_PASSWORD /opt/patchmon/backend/.env | cut -d'=' -f2)
redis-cli -a "$REDIS_PASS" FLUSHALL
```

### PatchMon - Agent ne se connecte pas

```bash
# Sur l'agent
patchmon-agent diagnostics

# Vérifier l'URL du serveur
cat /etc/patchmon/config.yml

# Tester la connexion
curl -v http://SERVEUR:3100/api/v1/health
```

### Grafana - "No data" dans les panels

1. Vérifier que la datasource Prometheus est configurée
2. Aller dans **Connections** → **Data Sources** → **Prometheus** → **Save & Test**
3. Vérifier que l'URL est `http://localhost:9090`
4. Rafraîchir le dashboard (F5)

---

## 📚 Ressources

### Outils utilisés

| Outil | Lien | Documentation |
|-------|------|---------------|
| **Vulnx/cvemap** | [github.com/projectdiscovery/cvemap](https://github.com/projectdiscovery/cvemap) | [Docs](https://docs.projectdiscovery.io/tools/cvemap/overview) |
| **PatchMon** | [github.com/PatchMon/PatchMon](https://github.com/PatchMon/PatchMon) | [Wiki](https://github.com/PatchMon/PatchMon/wiki) |
| **Grafana** | [grafana.com](https://grafana.com/) | [Docs](https://grafana.com/docs/) |
| **Prometheus** | [prometheus.io](https://prometheus.io/) | [Docs](https://prometheus.io/docs/) |
| **Node Exporter** | [github.com/prometheus/node_exporter](https://github.com/prometheus/node_exporter) | [README](https://github.com/prometheus/node_exporter#readme) |

### Références cybersécurité

| Ressource | Description |
|-----------|-------------|
| [CISA KEV Catalog](https://www.cisa.gov/known-exploited-vulnerabilities-catalog) | Vulnérabilités activement exploitées |
| [NVD - NIST](https://nvd.nist.gov/) | Base nationale des vulnérabilités |
| [IT-Connect](https://www.it-connect.fr/) | Tutoriels FR (inspiration initiale) |

---

## 📄 Licence

Ce projet est sous licence MIT. Voir le fichier [LICENSE](LICENSE) pour plus de détails.

---

## 🤝 Contribution

Les contributions sont les bienvenues ! N'hésitez pas à :

1. Fork le projet
2. Créer une branche (`git checkout -b feature/amelioration`)
3. Commit vos changements (`git commit -m 'Ajout de fonctionnalité'`)
4. Push sur la branche (`git push origin feature/amelioration`)
5. Ouvrir une Pull Request

---

## ✨ Remerciements

- [IT-Connect](https://www.it-connect.fr/) pour les tutoriels de qualité
- [ProjectDiscovery](https://projectdiscovery.io/) pour cvemap/Vulnx
- La communauté Open Source

---

**⭐ Si ce projet vous aide, n'hésitez pas à lui donner une étoile !**
