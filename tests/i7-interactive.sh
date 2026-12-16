#!/usr/bin/env bash
# Run the real ALIS preview against a simulated disk inventory only.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
cp alis.sh alis.conf alis-commons.{sh,conf} "$tmp"
mkdir "$tmp/configs"
cp configs/{alis-config-i7-10700,i7-interactive,i7-workload}.sh "$tmp/configs"
cd "$tmp"
cat > lsblk <<'MOCK'
#!/usr/bin/env bash
case "$*" in
    *'-dnro PATH') printf '/dev/sda\n/dev/sdb\n/dev/sdc\n' ;;
    *DISK-SEQ*/dev/sda) echo '/dev/sda disk 0 0 usb 1 boot usb 0 1' ;;
    *DISK-SEQ*) echo "${!#} disk 0 0 sata 1234 test serial id 88" ;;
    *MOUNTPOINTS*/dev/sdc) printf 'disk\npart /home\n' ;;
    *MOUNTPOINTS*) printf 'disk\npart\n' ;;
    *DISC-MAX*) echo '0 1048576' ;;
    *) echo "Visible ${!#}" ;;
esac
MOCK
cat > edit <<'MOCK'
#!/usr/bin/env bash
sed -i 's/^HOSTNAME=.*/HOSTNAME="editado"/' "$1"
MOCK
cat > change-disk <<'MOCK'
#!/usr/bin/env bash
sed -i 's|^DEVICE=.*|DEVICE="/dev/sda"|' "$1"
MOCK
chmod +x lsblk edit change-disk
export PATH="$tmp:$PATH" EDITOR="$tmp/edit"
preview() {
    printf '%s\n' "$@" | bash alis.sh --preview >result 2>prompts
    grep -q 'Visible /dev/sdb' result
    if grep -Eq 'Visible /dev/sd[ac]|Do you want to continue' result; then exit 1; fi
}
base=(1 '' ana '' '' '')
preview "${base[@]}" '' '' '' '' '' '' '' '' '' c
grep -q 'Sesión i3-wm' result
grep -q 'linux-zen' result
grep -q 'Vista previa finalizada' result
preview 1 n ana pc UTC latam n lts xfs 0 s zsh n e c
grep -q 'ana@editado' result
grep -q 'Sesión solo consola' result
grep -q 'TRIM false · swap 0' result
grep -q 'LUKS sí' result
grep -q 'linux-lts' result
preview "${base[@]}" s kde sddm linux ext4 4 n bash s g
grep -q 'Gestor gráfico sddm' result
grep -q '^DEVICE="/dev/sdb"' alis-i7-10700-*.conf
grep -q '^I7_TOOLS="s"' alis-i7-10700-*.conf
preview "${base[@]}" n zen ext4 8 n bash s q
EDITOR="$tmp/change-disk" preview "${base[@]}" n zen ext4 8 n bash s e q
grep -q 'Para cambiar de disco' prompts
if grep -q 'Vista previa finalizada' result; then exit 1; fi
if bash alis.sh -i -w >/dev/null 2>&1; then exit 1; fi
echo 'OK · gráfica, consola, edición, guardado, cancelación y filtro de discos'
