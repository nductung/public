#!/usr/bin/env bash

# ==========================================
# Toggle Network Priority & Proxy - macOS
# Rule:
#   USB 10/100 LAN -> Proxy OFF
#   Wi-Fi          -> Proxy ON
# ==========================================

USB="USB 10/100 LAN"
WIFI="Wi-Fi"
IPHONE="iPhone USB"
THUNDERBOLT="Thunderbolt Bridge"

# Host/Port dự phòng nếu Wi-Fi chưa có cấu hình proxy sẵn
DEFAULT_HOST="172.20.10.1"
DEFAULT_PORT="1082"

trim() {
    local s="$1"
    s="${s#"${s%%[![:space:]]*}"}"
    s="${s%"${s##*[![:space:]]}"}"
    printf '%s' "$s"
}

service_exists() {
    local target="$1"
    local item
    for item in "${SERVICES[@]}"; do
        [[ "$item" == "$target" ]] && return 0
    done
    return 1
}

set_proxy_off() {
    local svc
    for svc in "$WIFI" "$USB" "$IPHONE"; do
        service_exists "$svc" || continue
        networksetup -setwebproxystate "$svc" off 2>/dev/null || true
        networksetup -setsecurewebproxystate "$svc" off 2>/dev/null || true
        networksetup -setsocksfirewallproxystate "$svc" off 2>/dev/null || true
        networksetup -setautoproxystate "$svc" off 2>/dev/null || true
    done
}

set_proxy_on() {
    service_exists "$WIFI" || { echo "ERROR:05"; exit 1; }

    local cur_server cur_port
    cur_server=$(networksetup -getwebproxy "$WIFI" 2>/dev/null | awk '/^Server:/ {print $2}')
    cur_port=$(networksetup -getwebproxy "$WIFI" 2>/dev/null | awk '/^Port:/ {print $2}')

    if [[ -z "$cur_server" || -z "$cur_port" || "$cur_port" == "0" ]]; then
        networksetup -setwebproxy "$WIFI" "$PROXY_HOST" "$PROXY_PORT"
        networksetup -setsecurewebproxy "$WIFI" "$PROXY_HOST" "$PROXY_PORT"
        networksetup -setsocksfirewallproxy "$WIFI" "$PROXY_HOST" "$PROXY_PORT"
    fi

    networksetup -setwebproxystate "$WIFI" on || { echo "ERROR:05"; exit 1; }
    networksetup -setsecurewebproxystate "$WIFI" on || { echo "ERROR:05"; exit 1; }
    networksetup -setsocksfirewallproxystate "$WIFI" on || { echo "ERROR:05"; exit 1; }
}

is_usb_active() {
    service_exists "$USB" || return 1
    local info
    info=$(networksetup -getinfo "$USB" 2>/dev/null) || return 1
    if printf '%s\n' "$info" | grep -E "^IP address:" | grep -vq "none"; then
        return 0
    fi
    return 1
}

# ==========================================
# Get current network services
# ==========================================

ORDER_OUTPUT=$(networksetup -listnetworkserviceorder) || {
    echo "ERROR:01"
    exit 1
}

SERVICES=()
while IFS= read -r line; do
    if [[ "$line" =~ ^\*?\([0-9]+\)[[:space:]]+(.*)$ ]]; then
        svc=$(trim "${BASH_REMATCH[1]}")
        [[ -n "$svc" ]] && SERVICES+=("$svc")
    fi
done <<< "$ORDER_OUTPUT"

# ==========================================
# Check required services
# ==========================================

for service in "$USB" "$WIFI" "$IPHONE" "$THUNDERBOLT"; do
    if ! service_exists "$service"; then
        echo "ERROR:02"
        exit 1
    fi
done

FIRST="${SERVICES[0]}"

# ==========================================
# Build new order
# ==========================================

if [[ "$FIRST" == "$WIFI" ]]; then
    NEW_ORDER=(
        "$USB"
        "$WIFI"
        "$IPHONE"
        "$THUNDERBOLT"
    )
    TARGET="$USB"
else
    NEW_ORDER=(
        "$WIFI"
        "$USB"
        "$IPHONE"
        "$THUNDERBOLT"
    )
    TARGET="$WIFI"
fi

# Append other existing services
for service in "${SERVICES[@]}"; do
    already_in=0
    for item in "${NEW_ORDER[@]}"; do
        [[ "$item" == "$service" ]] && { already_in=1; break; }
    done
    [[ $already_in -eq 0 ]] && NEW_ORDER+=("$service")
done

# ==========================================
# Apply network order
# ==========================================

if sudo -n true 2>/dev/null; then
    sudo networksetup -ordernetworkservices "${NEW_ORDER[@]}" || {
        echo "ERROR:03"
        exit 1
    }
else
    networksetup -ordernetworkservices "${NEW_ORDER[@]}" || {
        echo "ERROR:03"
        exit 1
    }
fi

# ==========================================
# Apply Proxy Rule:
# USB 10/100 LAN -> Proxy OFF
# Wi-Fi          -> Proxy ON
# ==========================================

if [[ "$TARGET" == "$USB" ]]; then
    set_proxy_off || {
        echo "ERROR:04"
        exit 1
    }
    MSG="$TARGET -> Proxy OFF"
elif [[ "$TARGET" == "$WIFI" ]]; then
    set_proxy_on
    MSG="$TARGET -> Proxy ON"
else
    if is_usb_active; then
        set_proxy_off || {
            echo "ERROR:04"
            exit 1
        }
        MSG="$TARGET -> Proxy OFF"
    else
        set_proxy_on
        MSG="$TARGET -> Proxy ON"
    fi
fi

# ==========================================
# Output result
# ==========================================

osascript -e 'on run argv' -e 'display notification (item 1 of argv) with title "Notification"' -e 'end run' "$MSG"