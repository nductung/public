
#!/bin/bash

SERVICES=("Wi-Fi" "USB 10/100 LAN" "iPhone USB")

DEFAULT_HOST="172.20.10.1"
DEFAULT_PORT="1082"

# ==============================
# Parse arguments
# ==============================

ARG1="${1:-}"
ARG1_UPPER=$(echo "$ARG1" | tr '[:lower:]' '[:upper:]')

ACTION="TOGGLE"

if [[ "$ARG1_UPPER" == "ON" ]]; then

    ACTION="ON"
    PROXY_HOST="${2:-$DEFAULT_HOST}"
    PROXY_PORT="${3:-$DEFAULT_PORT}"

elif [[ "$ARG1_UPPER" == "OFF" ]]; then

    ACTION="OFF"

elif [[ -n "$ARG1" ]]; then

    # Có IP được truyền vào -> mặc định ON
    ACTION="ON"
    PROXY_HOST="$ARG1"
    PROXY_PORT="${2:-$DEFAULT_PORT}"

else

    # Không truyền tham số -> Toggle
    PROXY_HOST="$DEFAULT_HOST"
    PROXY_PORT="$DEFAULT_PORT"

fi

# ==============================
# Check proxy status
# ==============================

IS_PROXY_ON=false

for SERVICE in "${SERVICES[@]}"; do

    if networksetup -getnetworkserviceenabled "$SERVICE" 2>/dev/null | grep -q "Enabled"; then

        if networksetup -getwebproxy "$SERVICE" 2>/dev/null | grep -q "Enabled: Yes" || \
           networksetup -getsecurewebproxy "$SERVICE" 2>/dev/null | grep -q "Enabled: Yes" || \
           networksetup -getsocksfirewallproxy "$SERVICE" 2>/dev/null | grep -q "Enabled: Yes" || \
           networksetup -getautoproxyurl "$SERVICE" 2>/dev/null | grep -q "Enabled: Yes"; then

            IS_PROXY_ON=true
            break

        fi
    fi
done

# ==============================
# Determine action
# ==============================

if [[ "$ACTION" == "TOGGLE" ]]; then

    if [[ "$IS_PROXY_ON" == true ]]; then
        ACTION="OFF"
    else
        ACTION="ON"
    fi

fi

# ==============================
# Execute action
# ==============================

if [[ "$ACTION" == "OFF" ]]; then

    # Turn off all proxy types
    for SERVICE in "${SERVICES[@]}"; do

        if networksetup -getnetworkserviceenabled "$SERVICE" 2>/dev/null | grep -q "Enabled"; then

            networksetup -setwebproxystate "$SERVICE" off
            networksetup -setsecurewebproxystate "$SERVICE" off
            networksetup -setsocksfirewallproxystate "$SERVICE" off
            networksetup -setautoproxystate "$SERVICE" off

        fi
    done

    MSG="OFF Proxy"

else

    # Turn on proxy with specified host and port
    for SERVICE in "${SERVICES[@]}"; do

        if networksetup -getnetworkserviceenabled "$SERVICE" 2>/dev/null | grep -q "Enabled"; then

            networksetup -setwebproxy "$SERVICE" "$PROXY_HOST" "$PROXY_PORT"
            networksetup -setsecurewebproxy "$SERVICE" "$PROXY_HOST" "$PROXY_PORT"
            networksetup -setsocksfirewallproxy "$SERVICE" "$PROXY_HOST" "$PROXY_PORT"

            networksetup -setwebproxystate "$SERVICE" on
            networksetup -setsecurewebproxystate "$SERVICE" on
            networksetup -setsocksfirewallproxystate "$SERVICE" on

        fi
    done

    MSG="ON Proxy: $PROXY_HOST:$PROXY_PORT"

fi

# ==============================
# macOS Notification
# ==============================

osascript -e 'on run argv' \
    -e 'display notification (item 1 of argv) with title "Notification"' \
    -e 'end run' "$MSG"
