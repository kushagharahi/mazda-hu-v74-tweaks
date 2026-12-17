# Head Unit Tools

## `backup_usb/`
Plug-and-play USB kit to take a full backup of a Mazda Connect v74 head unit (`info/`, `mtd/`, `fs/`, and `emmc/`) directly onto a USB drive.

### Usage
1. Format a USB drive as **FAT32**.
2. Copy the contents of `tools/backup_usb/` to the root of the USB drive.
3. Plug the USB drive into the car — the CMU auto-triggers `autorun.sh` → `run.sh` on boot or hot-plug, disables the hardware watchdog so the HU doesn't reboot mid-backup, and displays on-screen progress dialogs.
4. Once complete, the backup is saved in `hu_backup_<timestamp>/` on the USB drive.

## `dev_ssh_usb/`
RAM-only Wi-Fi + SSH bridge for Mazda Connect v74. Joins your Wi-Fi network, opens a temporary `sshd` (default port `2222`) with key-only auth, disables the hardware watchdog for your dev session, and makes **zero** modifications to the HU root filesystem (everything resets on reboot).

### Setup & Deployment
1. Generate a dedicated RSA keypair (Mazda Connect's older `sshd` requires RSA):
   ```sh
   ssh-keygen -t rsa -b 2048 -f tools/dev_ssh_usb/hu_dev_rsa -N ""
   ```
2. Copy `.env.example` to `.env` and fill in your Wi-Fi SSID, password, and public key (from `hu_dev_rsa.pub`):
   ```sh
   cp tools/dev_ssh_usb/.env.example tools/dev_ssh_usb/.env
   ```
3. Format a USB drive as **FAT32** and copy `autorun.sh` and `.env` (plus your CMU autorun trigger files if needed) to the root of the USB drive. **Do not** copy your private key (`hu_dev_rsa`) onto the USB drive.
4. Plug the USB drive into the car. Once connected, the screen displays the HU's IP address and port (e.g. `192.168.x.x : 2222`).
5. Connect from your computer on the same Wi-Fi network:
   ```sh
   ssh -p 2222 -i tools/dev_ssh_usb/hu_dev_rsa root@<HU_IP>
   ```
   *(If modern OpenSSH rejects the HU's legacy host key algorithm, add `-o HostKeyAlgorithms=+ssh-rsa -o PubkeyAcceptedAlgorithms=+ssh-rsa`.)*
6. You can now `scp` patches over, run `sh apply.sh`, and `reboot` when done.

