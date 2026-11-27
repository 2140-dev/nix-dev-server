# Set up a dev server from a machine booted into a rescue system.
# Usage: init [--dry-run]

dry_run=0
if [ "${1:-}" = "--dry-run" ]; then
  dry_run=1
fi

die() {
  gum log --level error "$*"
  exit 1
}
info() { gum log --level info "$*"; }

nixstr() {
  local s=$1
  s=${s//\\/\\\\}
  s=${s//\"/\\\"}
  s=${s//\$\{/\\\$\{}
  printf '"%s"' "$s"
}

ask() {
  local header=$1 value=${2:-} answer
  answer=$(gum input --header "$header" --value "$value" --char-limit 0) || exit 1
  [ -n "$answer" ] || die "$header is required"
  printf '%s' "$answer"
}

[ -z "$(ls -A .)" ] || die "run in an empty directory"
command -v git >/dev/null || die "git is required"
gh auth status >/dev/null 2>&1 || die "log in with 'gh auth login' first"

ssh_rescue=(-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=10)

# Server
target=$(ask "Server IP (booted into the Hetzner rescue system)")
if [[ $target != *@* ]]; then
  target="root@$target"
fi
host=${target#*@}

info "reading $host"
probe=$(ssh "${ssh_rescue[@]}" "$target" bash -s <<'EOF'
set -e
for d in $(lsblk -dnbo NAME,TYPE | awk '$2 == "disk" && $1 !~ /^(zram|loop|ram)/ {print $1}'); do
  size=$(lsblk -dnbo SIZE "/dev/$d")
  id=$(for l in /dev/disk/by-id/*; do
         [ "$(readlink -f "$l")" = "/dev/$d" ] && basename "$l"
       done | grep -vE '^(wwn-|nvme-eui\.|nvme-nvme\.)|_[0-9]+$' |
       awk '{ print length, $0 }' | sort -n | head -1 | cut -d' ' -f2-)
  echo "disk $size $d ${id:-}"
done
echo "mem $(awk '/MemTotal/ {print int($2 / 1048576 + 0.5)}' /proc/meminfo)"
echo "cpu $(grep -m1 'model name' /proc/cpuinfo | cut -d: -f2 | sed 's/^ *//')"
echo "cores $(nproc)"
EOF
) || die "could not reach $target"

mapfile -t disks < <(awk '$1 == "disk" {print $2, $3, $4}' <<<"$probe" | sort -n -k1,1 -k2,2)
[ "${#disks[@]}" -gt 0 ] || die "no disks found on $host"
mem=$(awk '$1 == "mem" {print $2}' <<<"$probe")
cpu=$(awk '$1 == "cpu" {$1 = ""; print substr($0, 2)}' <<<"$probe")
cores=$(awk '$1 == "cores" {print $2}' <<<"$probe")

human() { numfmt --to=si --suffix=B "$1"; }
device() {
  local name=$1 id=$2
  if [ -n "$id" ]; then
    printf '/dev/disk/by-id/%s' "$id"
  else
    gum log --level warn "$name has no stable id; using /dev/$name"
    printf '/dev/%s' "$name"
  fi
}

# Smallest disk holds the system; any others become /data, /data2, ...
mounts=("/")
for ((i = 1; i < ${#disks[@]}; i++)); do
  if [ "$i" -eq 1 ]; then mounts+=("/data"); else mounts+=("/data$i"); fi
done

layout=""
for i in "${!disks[@]}"; do
  read -r size name id <<<"${disks[$i]}"
  layout+=$(printf '%-6s %-8s %s' "${mounts[$i]}" "$(human "$size")" "${id:-$name}")$'\n'
done
gum style --border rounded --padding "0 1" \
  "$cpu, $cores threads, ${mem} GB RAM" "" "$layout"

if [ "${#disks[@]}" -gt 1 ] && ! gum confirm "Use this disk layout?"; then
  if gum confirm "Use only the system disk and leave the others untouched?"; then
    disks=("${disks[0]}")
    mounts=("/")
  else
    die "edit disko.nix by hand for other layouts"
  fi
fi

# Developer
login=$(gh api user --jq .login)
hostname=$(ask "Hostname" "$(id -un)-dev")
[[ $hostname =~ ^[a-z0-9][a-z0-9-]*$ ]] || die "hostname: lowercase letters, digits and dashes"
username=$(ask "Username on the server" "$(id -un)")
[[ $username =~ ^[a-z_][a-z0-9_-]*$ ]] || die "username: lowercase letters, digits, _ and -"

key_options=()
while IFS= read -r line; do
  fp=$(ssh-keygen -lf - <<<"$line" | awk '{print $2}')
  key_options+=("$(awk '{print $1, $3}' <<<"$line") ${fp:7:12}|$line")
done < <({
  cat ~/.ssh/*.pub 2>/dev/null
  ssh-add -L 2>/dev/null
} | grep -E '^(ssh-|ecdsa-|sk-)' | sort -u -k2,2)
keys=()
if [ "${#key_options[@]}" -gt 0 ]; then
  mapfile -t keys < <(gum choose --no-limit --label-delimiter "|" \
    --header "SSH keys to log in with" "${key_options[@]}")
fi
if [ "${#keys[@]}" -eq 0 ]; then
  keys=("$(ask "SSH public key")")
fi

git_name=$(ask "Git name" "$(git config --global user.name || true)")
git_email=$(ask "Git email" "$(git config --global user.email || true)")

gpg_key=""
if command -v gpg >/dev/null; then
  gpg_options=()
  while IFS=: read -r fpr uid; do
    gpg_options+=("$uid ${fpr: -16}|$fpr")
  done < <(gpg --list-secret-keys --with-colons 2>/dev/null |
    awk -F: '$1 == "sec" {s = 1} $1 == "fpr" && s {f = $10; s = 0} $1 == "uid" && f {print f ":" $10; f = ""}')
  if [ "${#gpg_options[@]}" -gt 0 ]; then
    gpg_key=$(gum choose --label-delimiter "|" --header "GPG key for signing commits" \
      "${gpg_options[@]}" "don't sign|") || exit 1
  fi
fi

local_tz=$(readlink /etc/localtime 2>/dev/null | sed 's|.*zoneinfo/||')
time_zone=$(ask "Time zone" "${local_tz:-UTC}")
locale=$(ask "Locale" "en_US.UTF-8")
repo=$(ask "GitHub repository (public)" "$login/dev-server")
[[ $repo =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || die "repository: owner/name"
if gh repo view "$repo" >/dev/null 2>&1; then
  die "$repo already exists"
fi

# Files
cp -r "$TEMPLATE"/. .
chmod -R u+w .

{
  printf '{ config, ... }:\n\n{\n'
  printf '  imports = [ ./hardware-configuration.nix ];\n\n'
  printf '  networking.hostName = %s;\n' "$(nixstr "$hostname")"
  printf '  system.stateVersion = "26.05";\n'
  printf '  nixpkgs.config.allowUnfree = true;\n\n'
  printf '  services.workstation = {\n    enable = true;\n'
  printf '    user = {\n      name = %s;\n      sshKeys = [\n' "$(nixstr "$username")"
  for k in "${keys[@]}"; do printf '        %s\n' "$(nixstr "$k")"; done
  printf '      ];\n    };\n'
  printf '    autoUpgrade.flake = %s;\n' "$(nixstr "github:$repo#workstation")"
  printf '    timeZone = %s;\n' "$(nixstr "$time_zone")"
  printf '    locale = %s;\n' "$(nixstr "$locale")"
  printf '  };\n\n'
  # shellcheck disable=SC2016
  printf '  home-manager.users.${config.services.workstation.user.name}.programs.git = {\n'
  printf '    enable = true;\n'
  printf '    settings.user = {\n      name = %s;\n      email = %s;\n    };\n' \
    "$(nixstr "$git_name")" "$(nixstr "$git_email")"
  if [ -n "$gpg_key" ]; then
    printf '    signing = {\n      key = %s;\n      signByDefault = true;\n    };\n' "$(nixstr "$gpg_key")"
  fi
  printf '  };\n}\n'
} >configuration.nix

{
  printf '{\n  disko.devices.disk = {\n'
  for i in "${!disks[@]}"; do
    read -r size name id <<<"${disks[$i]}"
    dev=$(device "$name" "$id")
    if [ "$i" -eq 0 ]; then
      cat <<EOF
    system = {
      device = "$dev";
      type = "disk";
      content = {
        type = "gpt";
        partitions = {
          boot = {
            size = "1M";
            type = "EF02";
          };
          esp = {
            size = "512M";
            type = "EF00";
            content = {
              type = "filesystem";
              format = "vfat";
              mountpoint = "/boot";
              mountOptions = [ "umask=0077" ];
            };
          };
          root = {
            size = "100%";
            content = {
              type = "filesystem";
              format = "ext4";
              mountpoint = "/";
            };
          };
        };
      };
    };
EOF
    else
      label=${mounts[$i]#/}
      cat <<EOF
    $label = {
      device = "$dev";
      type = "disk";
      content = {
        type = "gpt";
        partitions.data = {
          size = "100%";
          content = {
            type = "filesystem";
            format = "ext4";
            mountpoint = "${mounts[$i]}";
          };
        };
      };
    };
EOF
    fi
  done
  printf '  };\n}\n'
} >disko.nix

git init -q -b main
git add -A
git commit -q -m "dev server: initial configuration"
info "wrote configuration.nix and disko.nix"

if [ "$dry_run" -eq 1 ]; then
  info "dry run: stopping before install"
  exit 0
fi

wiped=""
for i in "${!disks[@]}"; do
  read -r size name id <<<"${disks[$i]}"
  wiped+="  ${id:-$name} ($(human "$size"))"$'\n'
done
gum confirm "Install NixOS on $host? This erases:"$'\n'"$wiped" || die "cancelled"

# Install, with a host key generated here so the first login is verified.
extra=$(mktemp -d)
trap 'rm -rf "$extra"' EXIT
mkdir -p "$extra/etc/ssh"
ssh-keygen -q -t ed25519 -N "" -C "$hostname" -f "$extra/etc/ssh/ssh_host_ed25519_key"

nixos-anywhere \
  --flake ".#workstation" \
  --target-host "$target" \
  --build-on remote \
  --generate-hardware-config nixos-generate-config ./hardware-configuration.nix \
  --extra-files "$extra" \
  --ssh-option StrictHostKeyChecking=no \
  --ssh-option UserKnownHostsFile=/dev/null

mkdir -p ~/.ssh
ssh-keygen -R "$host" >/dev/null 2>&1 || true
ssh-keygen -R "$hostname" >/dev/null 2>&1 || true
printf '%s,%s %s\n' "$hostname" "$host" "$(cut -d' ' -f1,2 "$extra/etc/ssh/ssh_host_ed25519_key.pub")" >>~/.ssh/known_hosts

git add hardware-configuration.nix
git commit -q -m "dev server: hardware configuration"
gh repo create "$repo" --public --source . --push \
  --description "NixOS dev server ($hostname)" >/dev/null
info "pushed github.com/$repo"

remote=(ssh -o BatchMode=yes -o ConnectTimeout=5 -o HostKeyAlias="$hostname" "$username@$host")
info "waiting for $hostname to boot"
for _ in $(seq 60); do
  "${remote[@]}" true 2>/dev/null && break
  sleep 5
done
uid=$("${remote[@]}" id -u) || die "could not log in as $username@$host"

if [ -n "$gpg_key" ]; then
  gpg --export --armor "$gpg_key" | "${remote[@]}" gpg --import --quiet
  echo "$gpg_key:6:" | "${remote[@]}" gpg --import-ownertrust --quiet
  info "imported GPG key $gpg_key"
fi

if "${remote[@]}" systemctl is-active --quiet nixos-upgrade.timer; then
  info "auto-upgrade is following github:$repo"
fi

# Laptop SSH config
if ! grep -qE "^Host[[:space:]]+$hostname([[:space:]]|$)" ~/.ssh/config 2>/dev/null; then
  if gum confirm "Add 'Host $hostname' to ~/.ssh/config?"; then
    {
      printf '\nHost %s\n  HostName %s\n  User %s\n  HostKeyAlias %s\n  ForwardAgent yes\n' \
        "$hostname" "$host" "$username" "$hostname"
      if [ -n "$gpg_key" ]; then
        printf '  RemoteForward /run/user/%s/gnupg/S.gpg-agent %s\n' \
          "$uid" "$(gpgconf --list-dirs agent-extra-socket)"
      fi
      printf '  ExitOnForwardFailure yes\n'
    } >>~/.ssh/config
  fi
fi

gum style --border rounded --padding "0 1" "Done. ssh $hostname"
