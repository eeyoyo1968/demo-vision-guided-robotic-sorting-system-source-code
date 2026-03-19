#!/bin/bash

while true; do
  echo "Reviving SOCAT bridge..."
  sudo killall -9 socat 2>/dev/null
  socat pty,link=/tmp/ttyUR,raw,echo=0,waitslave tcp:192.168.2.2:54321,nodelay
  sleep 1
done