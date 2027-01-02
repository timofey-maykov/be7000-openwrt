# Remote router management

[Beam WRT · My routers](https://beamwrt.cc/en/#routers)

**1.6.13 Slim** · [Beam Home on your phone](beam-home.en.md)

To use Beam Home remotely, follow the steps below.

Start on your home network. Xiaomi BE7000 running Beam WRT 1.6.8 supports separate packages. No firmware flash or inbound ports required. Screenshots use test data and abbreviated keys and fingerprints. Open an image to enlarge it.

## How remote access is protected

**Who can connect**

Linking a router alone does not enable remote access. It stays off after installation. Enable only the features you need in local LuCI and keep confirmation on for each new session.

**What the server sees**

SSH encrypts commands and responses between your browser and router. For protected LuCI the browser establishes a TLS 1.3 connection to the router. The Beam WRT server briefly buffers packets in memory and forwards them. It does not decrypt the contents of these sessions or write them to the database.

**Keys and passwords**

Your private SSH key stays on your device. Only the public key is added to the router. The router checks the LuCI password. Enter it only in LuCI after verifying the fingerprint.

**What Beam WRT stores**

The service checks the router link and permissions. It stores router status and connection history including the account, router ID, access method, times, result and reason for closing. Scheduled cleanup removes events and closed session records older than 90 days.

**Protect yourself**

Use a trusted device and open your profile on beamwrt.cc. Site code runs in your browser and handles data before encryption and after decryption. If a fingerprint changes, stop and check it on your home network. If you lose a device, end sessions and revoke its key in local LuCI.

## 1. Link your router

In local LuCI open System → Beam WRT and link your profile. Open the provided link and confirm in your account within 10 minutes. Skip if already listed.

![Link your router](img/remote/en-link.png)

## 2. Register a passkey

On the main site open Profile → Sign-in methods → Passkeys and add a passkey on this device. Confirm with Touch ID or your device PIN. SSH uses a separate key pair.

![Register a passkey](img/remote/en-passkey.png)

## 3. Install from your profile

In My routers check the model and last six ID characters. Choose Install remote management and confirm. Stay online. The router checks the queue about every two minutes. Access stays off after installation.

![Install from your profile](img/remote/en-install.png)

## 4. Or install in LuCI

Alternatively use System → Beam WRT → Optional features → Remote management → Install. Reload LuCI and choose Configure. Only one installation is needed.

![Or install in LuCI](img/remote/en-local.png)

## 5. Choose permissions

Open System → Remote management in local LuCI. Keep confirmation enabled and grant only required permissions. Select Allow SSH for the terminal. In 1.0-r1 remote LuCI is a status indicator. For web access run /usr/sbin/beam-remote set allow_luci 1 in the local admin terminal and reload. Use 0 to revoke. Then enable remote access.

![Choose permissions](img/remote/en-permission.png)

## 6. Check availability

Return to My routers. Wait for the router to be available and check permissions. For web access only, skip the SSH steps after the next screen.

![Check availability](img/remote/en-online.png)

## 7. Locate both router fingerprints

On the router open Remote management → Status. The terminal uses the SSH host key fingerprint. LuCI uses the TLS certificate fingerprint. Copy the relevant full SHA256 line on a trusted local network.

![Locate both router fingerprints](img/remote/en-pins.png)

## 8. SSH · copy your public key

On the site open Browser SSH key → Copy key. Copy the complete top line including ssh-ed25519 and the Beam-browser label. The private key stays in your browser. Put the router SSH fingerprint in the lower field and confirm.

![SSH · copy your public key](img/remote/en-ssh.png)

## 9. SSH · add the browser

In local LuCI open System → Remote management → Add browser. Paste the public key, click Add browser and verify the label before confirming. This grants root access including direct SSH on your LAN.

![SSH · add the browser](img/remote/en-add.png)

## 10. SSH · verify the entry

Trusted browsers now shows the browser label and fingerprint for revocation. Register each device with its own key.

![SSH · verify the entry](img/remote/en-trusted.png)

## 11. LuCI · verify the certificate

Choose Open LuCI securely. Paste the TLS fingerprint from local LuCI or load it from a file. Remember it only on a personal device. Connect and use the router administrator credentials in LuCI after verification.

![LuCI · verify the certificate](img/remote/en-pin.png)

## 12. Confirm a new session

When opening LuCI or the SSH console, confirm with your passkey within two minutes. Stay signed in. In the terminal Tab completes commands, arrows recall history and Ctrl+C interrupts. Review pasted text before sending.

![Confirm a new session](img/remote/en-confirm.png)

## 13. End the session

Close the window and check Sessions and history. Router connections and user sessions are separate events. After a disconnection start a new session and check state before repeating commands.

![End the session](img/remote/en-history.png)

## 14. Disable access and revoke a key

If a device is lost, end all sessions and disable remote access. Revoke that browser key in local LuCI. Forget key only clears browser data. Disabling the service or unlinking leaves SSH keys on the router.

![Disable access and revoke a key](img/remote/en-stop.png)

## Troubleshooting

### No install button?

Use the same account on beamwrt.cc. Check the last report and installed packages. Update beam-fixes to r4 or newer in Fixes for 1.6.8. If the request expired after five minutes, check connectivity and retry after the next report.

### Why confirm again?

A saved fingerprint verifies the router. Each new session needs identity confirmation. Set up a passkey even with social sign-in. A new phone or cleared browser may need a new SSH key.

### How do I transfer a fingerprint?

After verification download the fingerprint. Keep beam-ssh-fingerprint.txt and beam-luci-fingerprint.txt separate. Load the corresponding file in each dialog. A single SHA256 line with a colon before the value in a UTF-8 file up to 256 bytes also works. It contains no private key and cannot grant access.

### Fingerprint mismatch or a blank page?

Stop. Check the router, fingerprint type and value locally. Confirm the reason for any certificate change before forgetting the old LuCI fingerprint. For loading failures reload the main site, check permissions and use an up-to-date browser outside private mode.

### Do I need a public IP? What can I share?

The router initiates the internet connection. NAT and CGNAT require no port forwarding. Use a trusted browser and the main site. Share only model, version, time and error text. Redact passwords, keys, cookies and linking URLs.
