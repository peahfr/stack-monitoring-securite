#!/bin/bash
#===============================================================================
# Script d'alerte pour CVEs critiques
# 
# Vérifie les nouvelles CVEs critiques et envoie des notifications.
# Supporte: Slack, Discord, Microsoft Teams, Email (via sendmail)
#
# Usage: ./alert-critical-cves.sh
# Cron recommandé: 0 8 * * * /opt/vulnx/alert-critical-cves.sh
#===============================================================================

set -euo pipefail

#-------------------------------------------------------------------------------
# CONFIGURATION - ⚠️ À MODIFIER
#-------------------------------------------------------------------------------

# Fichier de données CVE
CVE_FILE="/opt/vulnx/data/all-cves.json"

# Fichier pour tracker les CVEs déjà alertées
ALERTED_FILE="/opt/vulnx/data/alerted-cves.txt"

# Type de notification: slack, discord, teams, email, stdout
NOTIFICATION_TYPE="stdout"

# Webhooks (remplir selon le type choisi)
SLACK_WEBHOOK=""
DISCORD_WEBHOOK=""
TEAMS_WEBHOOK=""

# Email (si NOTIFICATION_TYPE=email)
EMAIL_TO=""
EMAIL_FROM="vulnx-alerts@localhost"

# Filtres
ALERT_ON_KEV="true"        # Alerter sur les CVEs dans le catalogue KEV
ALERT_ON_CRITICAL="true"   # Alerter sur les CVEs critiques
MIN_CVSS_SCORE="9.0"       # Score CVSS minimum pour alerte

#-------------------------------------------------------------------------------
# FONCTIONS
#-------------------------------------------------------------------------------

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1"
}

send_slack() {
    local message=$1
    curl -s -X POST -H 'Content-type: application/json' \
        --data "{\"text\": \"$message\"}" \
        "$SLACK_WEBHOOK" > /dev/null
}

send_discord() {
    local message=$1
    curl -s -X POST -H 'Content-type: application/json' \
        --data "{\"content\": \"$message\"}" \
        "$DISCORD_WEBHOOK" > /dev/null
}

send_teams() {
    local message=$1
    curl -s -X POST -H 'Content-type: application/json' \
        --data "{\"text\": \"$message\"}" \
        "$TEAMS_WEBHOOK" > /dev/null
}

send_email() {
    local subject=$1
    local body=$2
    echo "$body" | mail -s "$subject" -r "$EMAIL_FROM" "$EMAIL_TO"
}

send_notification() {
    local title=$1
    local message=$2
    
    case $NOTIFICATION_TYPE in
        slack)
            send_slack "🚨 *$title*\n$message"
            ;;
        discord)
            send_discord "🚨 **$title**\n$message"
            ;;
        teams)
            send_teams "🚨 **$title**\n\n$message"
            ;;
        email)
            send_email "$title" "$message"
            ;;
        stdout|*)
            echo "=========================================="
            echo "🚨 $title"
            echo "=========================================="
            echo "$message"
            echo ""
            ;;
    esac
}

get_new_critical_cves() {
    # Créer le fichier d'historique s'il n'existe pas
    touch "$ALERTED_FILE"
    
    # Extraire les CVEs critiques/KEV non encore alertées
    local filter='.[] | select('
    
    [[ "$ALERT_ON_CRITICAL" == "true" ]] && filter+='(.severity == "CRITICAL") or '
    [[ "$ALERT_ON_KEV" == "true" ]] && filter+='(.kev != null) or '
    filter+='(.cvss_score >= '"$MIN_CVSS_SCORE"'))'
    
    jq -r "$filter | .cve_id" "$CVE_FILE" 2>/dev/null | while read -r cve_id; do
        if ! grep -q "^${cve_id}$" "$ALERTED_FILE" 2>/dev/null; then
            echo "$cve_id"
        fi
    done
}

format_cve_details() {
    local cve_id=$1
    jq -r --arg id "$cve_id" '.[] | select(.cve_id == $id) | 
        "• \(.cve_id) - CVSS: \(.cvss_score // "N/A") - \(.severity // "N/A")\n  Vendor: \(.vendor // "N/A") | Product: \(.product // "N/A")\n  KEV: \(if .kev then "⚠️ OUI" else "Non" end) | PoC: \(if .poc then "⚠️ OUI" else "Non" end)"' \
        "$CVE_FILE" 2>/dev/null
}

#-------------------------------------------------------------------------------
# MAIN
#-------------------------------------------------------------------------------

main() {
    log "Vérification des nouvelles CVEs critiques..."
    
    if [[ ! -f "$CVE_FILE" ]]; then
        log "Fichier CVE non trouvé: $CVE_FILE"
        exit 1
    fi
    
    # Récupérer les nouvelles CVEs
    local new_cves
    new_cves=$(get_new_critical_cves)
    
    if [[ -z "$new_cves" ]]; then
        log "Aucune nouvelle CVE critique détectée."
        exit 0
    fi
    
    # Compter les nouvelles CVEs
    local count
    count=$(echo "$new_cves" | wc -l)
    
    log "$count nouvelle(s) CVE(s) critique(s) détectée(s) !"
    
    # Construire le message
    local message="$count nouvelle(s) CVE(s) critique(s) détectée(s):\n\n"
    
    while IFS= read -r cve_id; do
        local details
        details=$(format_cve_details "$cve_id")
        message+="$details\n\n"
        
        # Marquer comme alertée
        echo "$cve_id" >> "$ALERTED_FILE"
    done <<< "$new_cves"
    
    message+="\n🔗 Plus de détails sur: https://nvd.nist.gov/"
    
    # Envoyer la notification
    send_notification "Alerte CVE - $count nouvelle(s) vulnérabilité(s)" "$message"
    
    log "Notification envoyée."
}

main "$@"
