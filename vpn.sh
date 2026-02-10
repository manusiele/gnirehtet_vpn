#!/bin/bash

#############################################
# Auto VPN Connection & Phone Monitor Script
# Handles: Phone detection, APK install, VPN connection
#############################################

# Configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APK_FILE="${SCRIPT_DIR}/gnirehtet.apk"
GNIREHTET_BIN="${SCRIPT_DIR}/gnirehtet"
VPN_PORT=31416
CHECK_INTERVAL=5  # seconds between phone connectivity checks
LOG_FILE="${SCRIPT_DIR}/vpn_monitor.log"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

#############################################
# Logging function
#############################################
log() {
    echo -e "${BLUE}[$(date '+%Y-%m-%d %H:%M:%S')]${NC} $1" | tee -a "$LOG_FILE"
}

error() {
    echo -e "${RED}[$(date '+%Y-%m-%d %H:%M:%S')] ERROR:${NC} $1" | tee -a "$LOG_FILE"
}

success() {
    echo -e "${GREEN}[$(date '+%Y-%m-%d %H:%M:%S')] SUCCESS:${NC} $1" | tee -a "$LOG_FILE"
}

warning() {
    echo -e "${YELLOW}[$(date '+%Y-%m-%d %H:%M:%S')] WARNING:${NC} $1" | tee -a "$LOG_FILE"
}

#############################################
# Check if phone is connected
#############################################
is_phone_connected() {
    local device_count=$(adb devices | grep -w "device" | wc -l)
    [ "$device_count" -gt 0 ]
}

#############################################
# Wait for phone connection
#############################################
wait_for_phone() {
    log "Waiting for phone to connect..."
    while ! is_phone_connected; do
        echo -n "."
        sleep 2
    done
    echo ""
    success "Phone detected!"
}

#############################################
# Kill existing VPN processes
#############################################
cleanup_vpn() {
    log "Cleaning up existing VPN processes and ports..."
    
    local cleaned=false
    
    # Kill any existing gnirehtet processes by name
    if pgrep -f gnirehtet > /dev/null 2>&1; then
        local gni_pids=$(pgrep -f gnirehtet)
        log "Found gnirehtet processes: $gni_pids"
        pkill -9 -f gnirehtet 2>/dev/null
        success "Killed gnirehtet processes"
        cleaned=true
    fi
    
    # Kill processes using the VPN port
    local pids=$(sudo lsof -t -i :${VPN_PORT} 2>/dev/null)
    if [ -n "$pids" ]; then
        log "Found processes using port ${VPN_PORT}: $pids"
        sudo kill -9 $pids 2>/dev/null
        success "Killed processes on port ${VPN_PORT}"
        cleaned=true
    fi
    
    # Also check for any lingering adb reverse connections
    adb reverse --remove-all 2>/dev/null
    
    if [ "$cleaned" = false ]; then
        log "No existing VPN processes or port conflicts found"
    fi
    
    sleep 1
}

#############################################
# Install APK on phone
#############################################
install_apk() {
    log "Installing ${APK_FILE} on phone..."
    
    if [ ! -f "$APK_FILE" ]; then
        error "APK file not found: ${APK_FILE}"
        return 1
    fi
    
    # Try to install, -r flag allows reinstall
    if adb install -r "$APK_FILE" 2>&1 | tee -a "$LOG_FILE"; then
        success "APK installed successfully"
        return 0
    else
        warning "APK installation failed (might already be installed)"
        return 0  # Continue anyway, app might already be installed
    fi
}

#############################################
# Start VPN
#############################################
start_vpn() {
    log "Starting gnirehtet VPN..."
    
    if [ ! -x "$GNIREHTET_BIN" ]; then
        error "Gnirehtet binary not found or not executable: ${GNIREHTET_BIN}"
        return 1
    fi
    
    # Run gnirehtet in background
    "$GNIREHTET_BIN" run >> "$LOG_FILE" 2>&1 &
    local vpn_pid=$!
    
    sleep 3
    
    # Check if process is still running
    if ps -p $vpn_pid > /dev/null; then
        success "VPN started successfully (PID: ${vpn_pid})"
        echo $vpn_pid > "${SCRIPT_DIR}/.vpn_pid"
        return 0
    else
        error "VPN failed to start"
        return 1
    fi
}

#############################################
# Monitor phone connection and auto-reconnect
#############################################
monitor_connection() {
    log "Starting connection monitor (checking every ${CHECK_INTERVAL}s)..."
    log "Press Ctrl+C to stop monitoring"
    
    local was_connected=true
    
    while true; do
        if is_phone_connected; then
            if [ "$was_connected" = false ]; then
                success "Phone reconnected! Reinitializing..."
                cleanup_vpn
                sleep 2
                install_apk
                start_vpn
                was_connected=true
            fi
        else
            if [ "$was_connected" = true ]; then
                warning "Phone disconnected! Waiting for reconnection..."
                cleanup_vpn
                was_connected=false
            fi
        fi
        
        sleep $CHECK_INTERVAL
    done
}

#############################################
# Main execution
#############################################
main() {
    echo ""
    log "========================================="
    log "Auto VPN Connection & Monitor Script"
    log "========================================="
    echo ""
    
    # Check if adb is installed
    if ! command -v adb &> /dev/null; then
        error "adb is not installed. Please install Android Debug Bridge."
        exit 1
    fi
    
    # Initial setup
    log "Running initial adb devices check..."
    adb devices
    
    # Wait for phone if not connected
    if ! is_phone_connected; then
        wait_for_phone
    else
        success "Phone already connected"
    fi
    
    # Cleanup any existing VPN
    cleanup_vpn
    
    # Install APK
    install_apk
    
    # Start VPN
    if start_vpn; then
        echo ""
        success "VPN is running!"
        echo ""
        
        # Start monitoring
        monitor_connection
    else
        error "Failed to start VPN. Exiting."
        exit 1
    fi
}

# Handle Ctrl+C gracefully
trap 'echo ""; log "Shutting down..."; cleanup_vpn; exit 0' INT TERM

# Run main function
main
