# Hearth privacy policy

Updated December 31, 2026

This policy covers Hearth for iPhone and iPad, the self-hosted dashboard and this public project site. For questions about the app or a privacy request, contact Zain Pirani at [zainpirani@gmail.com](mailto:zainpirani@gmail.com).

## Who runs your home?

You choose the Hearth server. Its operator controls the data stored there, the people who can use it, hosting, backups and logs. That might be you or someone who invited you. Contact that operator about your household data. The project developer has no automatic access to a server you run. The in-app demo uses a sample home without requiring an account.

## What Hearth uses and why

- **Sign-in.** The server uses your name, email address, password hash, session information and connection details such as IP address to authenticate you and manage access. The app stores a session credential in Keychain, along with separate local preferences, saved addresses and cached home information. The web dashboard uses session cookies and can use temporary cookies during service sign-in.
- **Your home.** Your server stores layouts, room and device names, household membership, configured connections and credentials, scenes, automations and the information you add to tiles. This may include notes, reminders, calendar details and uploaded backgrounds. Server features process device states, commands, history and camera events. Authorized household members may see shared information, including who performed an action when Hearth knows.
- **Apple Home.** With permission, the app reads and controls compatible accessories and displays camera streams through Apple Home on your device. To match shared tiles and scenes across devices, the app can send your Hearth server salted matching codes derived from home, room, accessory and service information. Saved labels, settings, conditions and commands may also be shared. Treat these references as sensitive. An Apple Home camera stream uses Apple Home. Separately configured server cameras can use a relay on your server.
- **Camera and microphone.** The camera can scan a setup code. Optional wake on approach processes camera frames on the iPad. Voice commands use on-device transcription. If you enable two-way talk, the audio goes to the camera using its supported connection.
- **Ask Hearth.** Supported Apple devices can interpret requests on device. Performing an action can still send commands to your server or a connected device. If you use a server assistant, the server and its configured model provider can process your question and relevant device names and states.
- **Other services.** Depending on your choices, information needed for a feature goes to connected systems such as Home Assistant, a music provider, weather service, camera server, calendar, VPN or hosting provider. Notifications use push subscriptions, device tokens and alert content to deliver messages through Apple or a browser’s push service. Providers handle this information under their own terms. Review them before connecting a service.

## Website and support

GitHub hosts these public pages and processes connection information such as IP addresses for security. See the [GitHub privacy statement](https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement). This site has no advertising trackers. Hearth does not sell personal data or use your home information for advertising.

If you email support, your email address, message and any attachments are handled through Gmail to respond to your request and follow up. Correspondence is kept for as long as needed to handle the request and related follow-up, or where legally required. Contact the email above to request access, correction or deletion. Avoid sending credentials, camera views or household identifiers. GitHub issues are public and may be copied by others.

## Retention and deletion

The server keeps account and home settings until changed or deleted. The standard server prunes Activity after 60 days and its own sensor readings after 30 days when scheduled cleanup is running. Server versions, logs, backups and integrations can have different retention periods. Ask your operator about copies, including camera event images, and how to remove them.

To delete your account, open **Settings → Account → Delete Account** in Hearth and confirm. Signing out ends access on that device. It does not delete your account. Before deleting an owner account, check how this affects the rest of your household. Shared records, backups and data in other services can remain. Deleting Hearth does not delete your separate Apple or Home Assistant account.

You can remove integrations you manage and revoke permissions for Apple Home, local network, camera, microphone or notifications in system settings. You may lose related features. Contact your server operator for access, correction, export or deletion of data on that server. If the developer operates your server, email the address above.

## Changes

Updates will appear here with a revised date. For setup or account help, see [Hearth support](../support/README.md).
