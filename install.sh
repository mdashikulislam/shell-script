#!/bin/bash
set -e

if [ "$EUID" -ne 0 ]; then
  echo "Run as root: sudo bash php-host-setup.sh"
  exit
fi

clear
echo "=============================================="
echo "     PHP SERVER SETUP WITH                    "
echo "=============================================="

# Ask for domain name
read -p "Enter your domain name (example.com): " DOMAIN
if [ -z "$DOMAIN" ]; then
  echo "Domain is required!"
  exit 1
fi

# Ask PHP version
read -p "Enter PHP version to install (example: 8.3 / 8.4): " PHP_VERSION
if [ -z "$PHP_VERSION" ]; then
  echo "PHP version is required!"
  exit 1
fi

# Update System
apt update && apt upgrade -y
apt install -y software-properties-common curl unzip git ufw

# Add PHP Repo
add-apt-repository ppa:ondrej/php -y
apt update

# Install PHP + Extensions
apt install -y php$PHP_VERSION php$PHP_VERSION-fpm php$PHP_VERSION-cli \
php$PHP_VERSION-common php$PHP_VERSION-mysql php$PHP_VERSION-xml php$PHP_VERSION-mbstring \
php$PHP_VERSION-curl php$PHP_VERSION-zip php$PHP_VERSION-gd php$PHP_VERSION-bcmath php$PHP_VERSION-intl

systemctl enable php$PHP_VERSION-fpm
systemctl restart php$PHP_VERSION-fpm

# Install Nginx
apt install -y nginx
systemctl enable nginx
systemctl restart nginx

# Create website directory
mkdir -p /var/www/$DOMAIN/public
chown -R www-data:www-data /var/www/$DOMAIN
chmod -R 755 /var/www/$DOMAIN

# Add test index.php
echo "<?php phpinfo(); ?>" > /var/www/$DOMAIN/public/index.php

# Create Nginx configuration
cat > /etc/nginx/sites-available/$DOMAIN <<EOF
server {
    listen 80;
    server_name $DOMAIN www.$DOMAIN;

    root /var/www/$DOMAIN/public;
    index index.php index.html;

    location / {
        try_files \$uri /index.php?\$args;
    }

    location ~ \.php\$ {
        include snippets/fastcgi-php.conf;
        fastcgi_pass unix:/run/php/php$PHP_VERSION-fpm.sock;
    }

    location ~ /\.ht {
        deny all;
    }
}
EOF

ln -s /etc/nginx/sites-available/$DOMAIN /etc/nginx/sites-enabled/ || true
rm -f /etc/nginx/sites-enabled/default || true

nginx -t && systemctl reload nginx

# Install MySQL
apt install -y mysql-server
systemctl enable mysql
systemctl start mysql
mysql_secure_installation

# Install phpMyAdmin
apt install -y phpmyadmin

# Install Composer
curl -sS https://getcomposer.org/installer -o composer-setup.php
php composer-setup.php --install-dir=/usr/local/bin --filename=composer

# Install Git (if missing)
git --version >/dev/null 2>&1 || apt install -y git

# Allow Firewall
ufw allow OpenSSH
ufw allow 'Nginx Full'
ufw --force enable

# Enable SSL (optional)
read -p "Enable SSL with Let's Encrypt now? (y/n): " SSL
if [[ "$SSL" == "y" || "$SSL" == "Y" ]]; then
  apt install -y certbot python3-certbot-nginx
  certbot --nginx -d $DOMAIN -d www.$DOMAIN
fi

clear
echo "==========================================================="
echo " ✅ SERVER SETUP COMPLETED"
echo ""
echo " Website Root:      /var/www/$DOMAIN/public"
echo " Nginx Config:      /etc/nginx/sites-available/$DOMAIN"
echo " Test Page:         http://$DOMAIN"
echo " phpMyAdmin:        http://$DOMAIN/phpmyadmin"
echo ""
echo " Upload your PHP project files later into:"
echo "      /var/www/$DOMAIN/public"
echo "==========================================================="
