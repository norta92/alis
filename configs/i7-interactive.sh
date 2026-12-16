#!/usr/bin/env bash
# Sourced by alis.sh. Keep prompts and disk checks outside the installer steps.
# shellcheck disable=SC2034,SC2154
i7_prompt() {
    local label=$1 default=$2 pattern=$3 answer
    while true; do
        printf '%s [%s] ' "$label" "$default" >&2
        IFS= read -r answer || exit 1
        answer=${answer:-$default}
        [[ $answer != :q ]] || exit 0
        if [[ $answer =~ $pattern ]]; then
            REPLY=$answer
            return
        fi
        echo "Opción inválida." >&2
    done
}

i7_disk_id() {
    local info tree
    info=$(lsblk -dnrb -o PATH,TYPE,RO,RM,TRAN,SIZE,MODEL,SERIAL,WWN,DISK-SEQ "$1") || return 1
    [[ $info == "$1 disk 0 0 "* && $info != "$1 disk 0 0 usb "* ]] || return 1
    tree=$(lsblk -nr -o TYPE,MOUNTPOINTS "$1") || return 1
    [[ -n $tree ]] || return 1
    # Reject mounts, active swap, open encryption, RAID and LVM mappings.
    if grep -Evq '^(disk|part) *$' <<< "$tree"; then return 1; fi
    printf '%s' "$info"
}

i7_verify_disk() {
    local current
    if ! current=$(i7_disk_id "$DEVICE") || [[ $current != "$I7_DISK_ID" ]]; then
        echo "El disco cambió o está ocupado. Instalación cancelada." >&2
        exit 1
    fi
}

i7_setup() {
    local user host desktop kernel media swap luks tools path id rota discard profile generator
    local session manager shell fs zone console_map layout
    local -a disks=() identities=()
    echo "ALIS · i7-10700 · B560M DS3H · 24 GiB · UHD 630"
    echo "Enter acepta el valor sugerido. Escribí :q para salir."
    echo "Por defecto se borra el disco completo. Revisá el particionado antes de instalar."
    while read -r path; do
        [[ $path =~ ^/dev/(sd[a-z]+|vd[a-z]+|nvme[0-9]+n[0-9]+)$ ]] || continue
        id=$(i7_disk_id "$path") || continue
        disks+=("$path")
        identities+=("$id")
        printf '%s) ' "${#disks[@]}"
        lsblk -dn -o PATH,SIZE,MODEL,SERIAL,TRAN "$path"
    done < <(lsblk -dnro PATH)
    if (( ! ${#disks[@]} )); then
        echo "No hay discos internos disponibles sin montar." >&2
        exit 1
    fi
    while true; do
        i7_prompt "Número del disco destino" "" '^[1-9][0-9]{0,3}$'
        (( REPLY <= ${#disks[@]} )) && break
    done
    path=${disks[REPLY-1]}
    I7_DISK_ID=${identities[REPLY-1]}
    read -r rota discard < <(lsblk -dnrb -o ROTA,DISC-MAX "$path")
    media=hdd
    if [[ $rota == 0 && $discard =~ ^[1-9][0-9]*$ ]]; then
        i7_prompt "TRIM periódico en SSD (s/n)" s '^[sn]$'
        if [[ $REPLY == s ]]; then media=ssd; fi
    fi
    i7_prompt "Usuario en minúsculas (excepto root)" "" '^[a-z_][a-z0-9_-]{0,30}$'
    while [[ $REPLY == root ]]; do i7_prompt "Elegí otro usuario" "" '^[a-z_][a-z0-9_-]{0,30}$'; done
    user=$REPLY
    i7_prompt "Nombre del equipo" arch-i7 '^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$'
    host=$REPLY
    while true; do
        i7_prompt "Zona horaria (ej. America/Argentina/Buenos_Aires)" "${TIMEZONE#/usr/share/zoneinfo/}" '^[A-Za-z0-9_+/-]+$'
        zone=/usr/share/zoneinfo/$REPLY
        [[ -f $zone ]] && break
        echo "Zona no encontrada."
    done
    i7_prompt "Teclado (es/latam/us)" es '^(es|latam|us)$'
    layout=$REPLY
    console_map=$layout
    if [[ $layout == latam ]]; then console_map=la-latin1; fi
    i7_prompt "Instalar sesión gráfica (s/n)" s '^[sn]$'
    desktop="tty"
    session=''
    manager=auto
    if [[ $REPLY == s ]]; then
        desktop=i3
        echo "i3-wm · xfce · kde · gnome · mate · cinnamon · lxde · i3-gaps"
        echo "deepin · budgie · bspwm · awesome · qtile · openbox · leftwm · dusk"
        i7_prompt "Entorno" i3-wm '^(i3-wm|xfce|kde|gnome|mate|cinnamon|lxde|i3-gaps|deepin|budgie|bspwm|awesome|qtile|openbox|leftwm|dusk)$'
        session=$REPLY
        i7_prompt "Inicio gráfico (auto/gdm/sddm/lightdm/lxdm)" auto '^(auto|gdm|sddm|lightdm|lxdm)$'
        manager=$REPLY
    fi
    i7_prompt "Kernel (zen/linux/lts/hardened)" zen '^(zen|linux|lts|hardened)$'
    kernel=$REPLY
    i7_prompt "Sistema de archivos (ext4/btrfs/xfs/f2fs)" ext4 '^(ext4|btrfs|xfs|f2fs)$'
    fs=$REPLY
    i7_prompt "Swap en GiB (0/4/8/16)" 8 '^(0|4|8|16)$'
    swap=$((REPLY * 1024))
    i7_prompt "Cifrar raíz con LUKS (s/n)" n '^[sn]$'
    luks=''
    if [[ $REPLY == s ]]; then luks=ask; fi
    i7_prompt "Shell (bash/zsh/fish/dash)" bash '^(bash|zsh|fish|dash)$'
    shell=$REPLY
    i7_prompt "Instalar Git, CMake, Ninja, ccache y asistente para IA (s/n)" s '^[sn]$'
    tools=$REPLY

    I7_TMP=$(mktemp -d)
    trap 'rm -rf -- "${I7_TMP:?}"' EXIT
    readonly I7_TMP
    generator="$PWD/configs/alis-config-i7-10700.sh"
    cp alis.conf "$I7_TMP/alis.conf"
    (cd "$I7_TMP" && bash "$generator" "$desktop" "$kernel" "$media" >/dev/null)
    profile="$I7_TMP/alis-i7-10700-$desktop.conf"
    # All replacements below are restricted to the menu's validated values.
    sed -i -E "
        s|^TIMEZONE=.*|TIMEZONE=\"$zone\"|
        s|^KEYS=.*|KEYS=\"$console_map\"|
        s|^KEYMAP=.*|KEYMAP=\"KEYMAP=$console_map\"|
        s|^KEYLAYOUT=.*|KEYLAYOUT=\"$layout\"|
        s|^DEVICE=.*|DEVICE=\"$path\"|
        s|^USER_NAME=.*|USER_NAME=\"$user\"|
        s|^HOSTNAME=.*|HOSTNAME=\"$host\"|
        s|^SWAP_SIZE=.*|SWAP_SIZE=\"${swap/#0/}\"|
        s|^(LUKS_PASSWORD(_RETYPE)?)=.*|\1=\"$luks\"|
        s|^DESKTOP_ENVIRONMENT=.*|DESKTOP_ENVIRONMENT=\"$session\"|
        s|^DISPLAY_MANAGER=.*|DISPLAY_MANAGER=\"$manager\"|
        s|^CUSTOM_SHELL=.*|CUSTOM_SHELL=\"$shell\"|
        s|^FILE_SYSTEM_TYPE=.*|FILE_SYSTEM_TYPE=\"$fs\"|
        s|^PARTITION_MODE=.*|PARTITION_MODE=\"auto\"|
    " "$profile"
    printf '\nI7_TOOLS="%s"\n' "$tools" >> "$profile"
    ALIS_CONF_FILE=$profile
    I7_TARGET=$path
    WARNING_CONFIRM=true
}

i7_load() {
    # shellcheck disable=SC1090
    source "$ALIS_CONF_FILE"
    sanitize_variables
    if [[ $DEVICE != "$I7_TARGET" ]]; then
        echo "Para cambiar de disco, reiniciá el asistente." >&2
        exit 1
    fi
    check_variables
    [[ $I7_TOOLS =~ ^[sn]$ ]] || { echo "I7_TOOLS debe ser s o n"; exit 1; }
    [[ $LOG_TRACE == false ]] || { echo "Desactivá LOG_TRACE para proteger las contraseñas."; exit 1; }
    if [[ $I7_TOOLS == s && ! -r configs/i7-workload.sh ]]; then
        echo "Falta configs/i7-workload.sh. Usá el repositorio completo."
        exit 1
    fi
    if [[ ! -f $TIMEZONE || ! $SWAP_SIZE =~ ^[0-9]*$ || $USER_NAME == root ]]; then
        echo "Revisá TIMEZONE, SWAP_SIZE y USER_NAME." >&2
        exit 1
    fi
    if [[ ! -d /sys/firmware/efi && $BOOTLOADER != auto && $BOOTLOADER != grub ]]; then
        echo "En BIOS usá grub o auto." >&2
        exit 1
    fi
    i7_verify_disk
}

i7_summary() {
    local encryption=no boot=$BOOTLOADER
    if [[ -n $LUKS_PASSWORD ]]; then encryption=sí; fi
    if [[ $boot == auto ]]; then
        boot=grub
        if [[ -d /sys/firmware/efi ]]; then boot=systemd; fi
    fi
    echo "── Resumen · $USER_NAME@$HOSTNAME · $CUSTOM_SHELL ──"
    echo "Teclado $KEYS · $TIMEZONE · ${LOCALE_CONF[*]}"
    echo "Particionado $PARTITION_MODE · $FILE_SYSTEM_TYPE · LVM $LVM · LUKS $encryption"
    echo "TRIM $DEVICE_TRIM · swap ${SWAP_SIZE:-0} MiB · reinicio $REBOOT"
    echo "Arranque $boot · kernels linux $KERNELS · UKI $UKI"
    if [[ $boot == systemd && $UKI == false ]]; then echo "Predeterminado $SYSTEMD_BOOT_KERNEL"; fi
    echo "Sesión ${DESKTOP_ENVIRONMENT:-solo consola} · vídeo ${DISPLAY_DRIVER:-sin paquetes extra} · herramientas $I7_TOOLS"
    if [[ -n $DESKTOP_ENVIRONMENT ]]; then echo "Gestor gráfico $DISPLAY_MANAGER"; fi
    echo "ATENCIÓN · Se pueden perder todos los datos de $DEVICE"
    lsblk -o PATH,SIZE,MODEL,SERIAL,FSTYPE,LABEL "$DEVICE"
}

i7_review() {
    local editor=${EDITOR:-vim} valid
    while true; do
        valid=no
        if bash -n "$ALIS_CONF_FILE" && (i7_load && i7_summary); then
            valid=yes
        fi
        if [[ $valid == yes ]]; then
            i7_prompt "continuar / editar todo / guardar copia y salir / salir (c/e/g/q)" c '^[cegq]$'
        else
            i7_prompt "Configuración inválida. Editar o salir (e/q)" q '^[eq]$'
        fi
        case $REPLY in
            e)
                echo "Configuración Bash de confianza. Usá ask para las contraseñas."
                if ! command -v "$editor" >/dev/null; then editor="vi"; fi
                "$editor" "$ALIS_CONF_FILE"
                ;;
            g)
                local saved
                saved=$(mktemp ./alis-i7-10700-XXXXXXXX.conf)
                cp "$ALIS_CONF_FILE" "$saved"
                echo "Copia privada guardada en $saved. No se instaló nada."
                exit 0 ;;
            q) exit 0 ;;
            c) break ;;
        esac
    done
    i7_load
    if [[ $1 == --preview ]]; then
        echo "Vista previa finalizada. No se inició la instalación."
        exit 0
    fi
    if mountpoint -q "$MNT_DIR" || mountpoint -q "$MNT_DIR/boot"; then
        echo "Hay un sistema montado en $MNT_DIR. Instalación cancelada."
        exit 1
    fi
    [[ $EUID == 0 && -t 0 && -d /run/archiso ]] || { echo "Usá una terminal como root desde Arch ISO."; exit 1; }
    printf 'Para autorizar la pérdida de datos escribí BORRAR %s: ' "$DEVICE"
    IFS= read -r REPLY
    [[ $REPLY == "BORRAR $DEVICE" ]] || exit 0
    WARNING_CONFIRM=true
}
