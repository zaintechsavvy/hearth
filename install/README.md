# Set up Hearth

Hearth has two parts. A server keeps your household’s dashboard, and the app or a browser opens it. One server can serve everyone in the house.

## If someone already runs Hearth

Ask for their Hearth address and a household invite. Join their network, choose **Connect to a server** and enter the address. Use your own account. You don’t need their Home Assistant token or a second installation.

## If you run Home Assistant OS

Open **Settings → Apps** (called **Add-ons** on older versions). In the store menu, choose **Repositories** and add the address below.

https://github.com/zaintechsavvy/hearth

Install **Hearth**, start it and choose **Open web UI**. Create your account and save the address of that page. See the [add-on guide](https://github.com/zaintechsavvy/hearth/blob/main/homeassistant-addon/hearth/DOCS.md) for configuration and backups.

## If you prefer Docker

Follow the [Docker Compose guide](https://github.com/zaintechsavvy/hearth/blob/main/docs/install.md#docker) on a supported, always-on machine. Keep its data and secrets backed up. Open Hearth on that machine’s address, usually on port 3000.

## Connect your devices

On iPhone or iPad, choose **Connect to a server**. Use the full Hearth address that works in Safari, for example **http://homeassistant.local:3000** on a trusted home network. Allow local network access. You can also scan the setup code from your Hearth web dashboard.

To bring in Home Assistant devices, the owner can open **Settings → Connections**, add Home Assistant and supply its address and a long-lived access token from their profile. Only enter a token in a server you trust. Your existing automations stay in Home Assistant.

Apple Home access is optional. Grant permission on the Apple device that will show your accessories or camera. Other household members need their own permissions.

## Take Hearth with you

Home Wi-Fi is enough for local use. For cellular or other networks, use a private VPN or a properly configured HTTPS connection. See [Hearth support](../support/README.md) for the connection tests and Away settings.
