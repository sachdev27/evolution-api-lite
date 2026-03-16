#!/bin/bash

# Evolution API Routine Check Script
# This script automates the process of creating an instance, connecting, sending a message, and cleanup.

# Configuration
BASE_URL="http://localhost:8080"
API_KEY="429683C4C977415CAAFCCE10F7D57E11"
INSTANCE_NAME="RoutineCheck_$(date +%s)"

# Colors for output
GREEN='\033[0;32m'
RED='\033[0;31m'
NC='\033[0m' # No Color
BLUE='\033[0;34m'

echo -e "${BLUE}=== Evolution API Routine Check ===${NC}"
echo -e "Instance Name: ${INSTANCE_NAME}"

# --- Helper: API Call ---
api_call() {
  local method=$1
  local path=$2
  local data=$3
  
  if [ -n "$data" ]; then
    curl -s -X "$method" "$BASE_URL$path" \
      -H "Content-Type: application/json" \
      -H "apikey: $API_KEY" \
      -d "$data"
  else
    curl -s -X "$method" "$BASE_URL$path" \
      -H "apikey: $API_KEY"
  fi
}

# 1. Create Instance
echo -e "\n${BLUE}[1/5] Creating Instance...${NC}"
CREATE_RES=$(api_call "POST" "/instance/create" "{\"instanceName\": \"$INSTANCE_NAME\", \"integration\": \"WHATSAPP-BAILEYS\", \"qrcode\": true}")

if echo "$CREATE_RES" | jq -e '.instance' > /dev/null; then
  echo -e "${GREEN}Instance created successfully.${NC}"
else
  echo -e "${RED}Failed to create instance: $CREATE_RES${NC}"
  exit 1
fi

# 2. Connect and Scan QR
echo -e "\n${BLUE}[2/5] Connection Phase${NC}"
echo -e "Requesting QR code..."
CONNECT_RES=$(api_call "GET" "/instance/connect/$INSTANCE_NAME")

QR_BASE64=$(echo "$CONNECT_RES" | jq -r '.base64' 2>/dev/null)

if [ "$QR_BASE64" != "null" ] && [ -n "$QR_BASE64" ]; then
  echo -e "${GREEN}QR Code retrieved successfully.${NC}"
  
  # Generate HTML file for easy scanning
  cat <<EOF > qrcode.html
<!DOCTYPE html>
<html>
<head>
    <title>Evolution API QR Code</title>
    <style>
        body { display: flex; flex-direction: column; align-items: center; justify-content: center; height: 100vh; margin: 0; font-family: sans-serif; background: #f0f2f5; }
        .card { background: white; padding: 20px; border-radius: 10px; box-shadow: 0 4px 6px rgba(0,0,0,0.1); text-align: center; }
        img { width: 300px; height: 300px; margin-top: 20px; }
        h2 { color: #128c7e; }
    </style>
</head>
<body>
    <div class="card">
        <h2>Scan this QR Code</h2>
        <p>Open WhatsApp on your phone > Settings > Linked Devices > Link a Device</p>
        <img src="$QR_BASE64" alt="QR Code">
        <p style="color: #666; margin-top: 20px;">Instance: <strong>$INSTANCE_NAME</strong></p>
    </div>
</body>
</html>
EOF

  echo -e "\n${BLUE}ACTION REQUIRED:${NC}"
  echo -e "1. Open the following file in your browser to scan the QR code:"
  echo -e "${GREEN}file://$(pwd)/qrcode.html${NC}"
  echo -e "2. Scan the code with your WhatsApp app."
else
  echo -e "${RED}Failed to get QR code. Full response: $CONNECT_RES${NC}"
  # Check if already connected
  STATE=$(api_call "GET" "/instance/connectionState/$INSTANCE_NAME" | jq -r '.instance.state')
  if [ "$STATE" == "open" ]; then
    echo -e "${GREEN}Instance is already connected!${NC}"
  else
    exit 1
  fi
fi

echo -e "\n${BLUE}ACTION REQUIRED:${NC} Scan the QR code with your phone."
read -p "Once you have scanned and authenticated, press [ENTER] to continue..."

# Polling connection state
echo -e "Verifying connection state..."
while true; do
  STATE=$(api_call "GET" "/instance/connectionState/$INSTANCE_NAME" | jq -r '.instance.state')
  if [ "$STATE" == "open" ]; then
    echo -e "${GREEN}Connection confirmed: OPEN${NC}"
    break
  elif [ "$STATE" == "close" ]; then
     echo -e "${RED}Connection closed. Did you scan correctly?${NC}"
     exit 1
  else
    echo -e "Current state: $STATE... waiting 5s"
    sleep 5
  fi
done

# 3. Send Test Message
echo -e "\n${BLUE}[3/5] Sending Test Message${NC}"
read -p "Enter recipient phone number (with country code, e.g., 919921939226): " RECIPIENT
read -p "Enter message text [Default: Hello from Automation!]: " MSG_TEXT
MSG_TEXT=${MSG_TEXT:-"Hello from Automation!"}

echo -e "Sending message to $RECIPIENT..."
SEND_RES=$(api_call "POST" "/message/sendText/$INSTANCE_NAME" "{\"number\": \"$RECIPIENT\", \"text\": \"$MSG_TEXT\"}")

if echo "$SEND_RES" | jq -e '.key' > /dev/null; then
  echo -e "${GREEN}Message sent successfully!${NC}"
else
  echo -e "${RED}Failed to send message: $SEND_RES${NC}"
fi

# 4. Logout
echo -e "\n${BLUE}[4/5] Logging out...${NC}"
LOGOUT_RES=$(api_call "DELETE" "/instance/logout/$INSTANCE_NAME")
echo -e "Logout response: $LOGOUT_RES"

# 5. Delete
echo -e "\n${BLUE}[5/5] Deleting Instance...${NC}"
DELETE_RES=$(api_call "DELETE" "/instance/delete/$INSTANCE_NAME")
echo -e "Delete response: $DELETE_RES"

echo -e "\n${GREEN}=== Routine Check Completed ===${NC}"
