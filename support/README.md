# Hearth support

For help with the iPhone or iPad app, email Zain Pirani at [zainpirani@gmail.com](mailto:zainpirani@gmail.com). Include your Hearth version, your iOS or iPadOS version, what you tried and what happened. Leave out passwords, tokens, server addresses, camera pictures and anything that identifies your home.

## How do I try it?

On iOS or iPadOS 26 or later, open the app and choose **Try the demo**. The sample home runs without an account or server. To switch to a real home, choose **Settings → Account → Leave Demo Home**.

## What address do I enter?

Use the address that opens your household’s Hearth dashboard in Safari. It usually ends in **:3000**. Home Assistant often runs on port 8123, which is a different service. The public website you’re reading here cannot sign you in.

If someone already runs Hearth at home, ask them for the address and an invitation. If you’re setting up a new home, follow the [installation guide](../install/README.md).

## Why does it work on Wi-Fi but not on cellular?

Home is usually a local address. In **Settings → Account**, add an optional Away address for the same server and tap **Save Away address**. Try **Test Home** on your own Wi-Fi. Then switch to cellular, connect your private network if needed and try **Test Away**. Hearth can switch between saved addresses when it can reach the server.

A Tailscale address needs an authorized Tailscale connection. You can use [VPN On Demand](https://tailscale.com/docs/features/client/ios-vpn-on-demand) to connect automatically. Test the full Away address in Safari first. If it won’t open there either, check access with the person running Hearth. Keep unencrypted local addresses off the public internet.

## Why is an Apple Home camera missing?

Check the live view in Apple’s Home app on this device. Review Hearth’s Apple Home permission in system settings. Each household member needs separate access to the Apple home. A Hearth invitation alone doesn’t grant that access.

## Where can I see what changed?

Open **Activity**, choose a category like **Doors and locks**, then expand a grouped row to see individual times. A name appears only if Hearth knows which account was involved.

## How do I remove my account?

While connected to your server, open **Settings → Account → Delete Account** and follow the confirmation steps. Signing out only ends your session. If you can’t reach the server, contact its operator. See the [privacy policy](../privacy/README.md) for details about shared data, backups and permissions.

## Reporting a problem

You can also [open a public GitHub issue](https://github.com/zaintechsavvy/hearth/issues) for a reproducible bug. Use email for sensitive reports. Please don’t include secrets in either channel.
