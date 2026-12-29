#!/bin/bash
# Runs once when the Auto Scaling group starts a new web server.
# Replace <YOUR_DATADOG_API_KEY> in the launch template. Never commit the real key.
set -e

# Set hostname for the web server
sudo hostnamectl set-hostname nuel.com-002-web-server

# Update server packages
sudo apt update -y
sudo apt upgrade -y

# Install Apache and EFS dependencies
sudo apt install -y apache2 nfs-common stunnel4 git binutils

# Create web directory
mkdir -p /home/ubuntu/webserver

# Install the Datadog Agent for host metrics
DD_API_KEY="<YOUR_DATADOG_API_KEY>" DD_SITE="datadoghq.com" \
  bash -c "$(curl -L https://install.datadoghq.com/scripts/install_script_agent7.sh)"
