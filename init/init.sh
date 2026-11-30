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
set -E
trap 'die "failed at line $LINENO: $BASH_COMMAND"' ERR

# Prompts in the terminal's own colour, readable on dark and light themes.
export GUM_INPUT_HEADER_FOREGROUND="" GUM_INPUT_HEADER_BOLD=1
export GUM_CHOOSE_HEADER_FOREGROUND="" GUM_CHOOSE_HEADER_BOLD=1
export GUM_CONFIRM_PROMPT_FOREGROUND="" GUM_CONFIRM_PROMPT_BOLD=1

nixstr() {
  local s=$1
  s=${s//\\/\\\\}
  s=${s//\"/\\\"}
  s=${s//\$\{/\\\$\{}
  printf '"%s"' "$s"
}

# ask HEADER [DEFAULT] [PATTERN] [HINT]: re-asks until the answer matches.
ask() {
  local header=$1 value=${2:-} pattern=${3:-.} hint=${4:-"$1 is required"} answer
  while :; do
    answer=$(gum input --header "$header" --value "$value" --char-limit 0) || exit 1
    [[ $answer =~ $pattern ]] && break
    gum log --level error "$hint"
    value=$answer
  done
  printf '%s' "$answer"
}

[ -z "$(ls -A .)" ] || die "run in an empty directory"
command -v git >/dev/null || die "git is required"

ssh_rescue=(-o PasswordAuthentication=no -o KbdInteractiveAuthentication=no -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=10)

# Server
target=""
while :; do
  target=$(ask "Server IP (booted into the Hetzner rescue system)" "$target")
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
cat ~/.ssh/authorized_keys "/etc/ssh/authorized_keys.d/$(id -un)" 2>/dev/null |
  awk '{ for (i = 1; i <= NF; i++) if ($i ~ /^(ssh-|ecdsa-|sk-)/) { $1 = $1; print "key", substr($0, index($0, $i)); break } }'
EOF
  ) && break
  gum log --level error "could not log in to $target with your SSH key; check the address and that rescue was activated with your key"
done

mapfile -t disks < <(awk '$1 == "disk" {print $2, $3, $4}' <<<"$probe" | sort -n -k1,1 -k2,2)
[ "${#disks[@]}" -gt 0 ] || die "no disks found on $host"
mem=$(awk '$1 == "mem" {print $2}' <<<"$probe")
cpu=$(awk '$1 == "cpu" {$1 = ""; print substr($0, 2)}' <<<"$probe")
cores=$(awk '$1 == "cores" {print $2}' <<<"$probe")

# The keys that just logged in to the rescue system, narrowed to the ones
# this laptop holds.
mapfile -t server_keys < <(awk '$1 == "key" {print substr($0, 5)}' <<<"$probe")
local_keys=$({
  cat ~/.ssh/*.pub 2>/dev/null || true
  ssh-add -L 2>/dev/null || true
} | awk '{print $2}')
keys=()
for k in "${server_keys[@]}"; do
  grep -qxF -- "$(awk '{print $2}' <<<"$k")" <<<"$local_keys" && keys+=("$k")
done
if [ "${#keys[@]}" -eq 0 ]; then
  keys=("${server_keys[@]}")
fi
if [ "${#keys[@]}" -eq 0 ]; then
  keys=("$(ask "SSH public key" "" '^(ssh-|ecdsa-|sk-)' "paste a public key (ssh-ed25519 AAAA...)")")
fi
held=""
for k in "${keys[@]}"; do
  grep -qxF -- "$(awk '{print $2}' <<<"$k")" <<<"$local_keys" && held=1
done
key_list=""
[ -n "$held" ] || key_list+="none of these keys are on this laptop"$'\n'
for k in "${keys[@]}"; do
  key_list+="key    $(ssh-keygen -lf - <<<"$k" | awk '{print $2}') $(awk '{print $3}' <<<"$k")"$'\n'
done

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
  "$cpu, $cores threads, ${mem} GB RAM" "" "$layout" "$key_list"

if [ -z "$held" ] && ! gum confirm --default=false \
  "None of these keys are on this laptop; you may not be able to log in after the install. Continue?"; then
  die "load your key into ssh-agent or ~/.ssh and run init again"
fi

# Logging in after the install and forwarding to the server both need the
# key in ssh-agent.
if [ -n "$held" ]; then
  agent_rc=0
  ssh-add -l >/dev/null 2>&1 || agent_rc=$?
  agent_keys=""
  if [ "$agent_rc" -eq 0 ]; then
    agent_keys=$(ssh-add -L | awk '{print $2}')
  fi
  in_agent=""
  private=""
  for k in "${keys[@]}"; do
    blob=$(awk '{print $2}' <<<"$k")
    if grep -qxF -- "$blob" <<<"$agent_keys"; then
      in_agent=1
    fi
    for pub in ~/.ssh/*.pub; do
      if [ -f "${pub%.pub}" ] && [ "$(awk '{print $2}' "$pub")" = "$blob" ]; then
        private=${pub%.pub}
      fi
    done
  done
  if [ -z "$in_agent" ]; then
    if [ "$agent_rc" -eq 2 ]; then
      die "no ssh-agent is running; start one, add your key with ssh-add and run init again"
    fi
    [ -n "$private" ] || die "add your key to ssh-agent with ssh-add and run init again"
    gum confirm "Your key is not in ssh-agent, which the install and the server need. Add $private now?" ||
      die "add your key with 'ssh-add $private' and run init again"
    ssh-add "$private" || die "could not add $private to ssh-agent"
  fi
fi

if [ "${#disks[@]}" -gt 1 ] && ! gum confirm "Use this disk layout?"; then
  if gum confirm "Use only the system disk and leave the others untouched?"; then
    disks=("${disks[0]}")
    mounts=("/")
  else
    die "edit disko.nix by hand for other layouts"
  fi
fi

# Developer
hostname=$(ask "Hostname" "$(id -un)-dev" '^[a-z0-9][a-z0-9-]*$' \
  "hostname: lowercase letters, digits and dashes")
username=$(ask "Username on the server" "$(id -un)" '^[a-z_][a-z0-9_-]*$' \
  "username: lowercase letters, digits, _ and -")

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

# Files
cp -r "$TEMPLATE"/. .
chmod -R u+w .

ssh_keys=""
for k in "${keys[@]}"; do
  ssh_keys+=$'\n'"        $(nixstr "$k")"
done
signing=""
if [ -n "$gpg_key" ]; then
  signing="
      signing = {
        key = $(nixstr "$gpg_key");
        signByDefault = true;
      };"
fi

cat >configuration.nix <<EOF
{ config, ... }:

{
  imports = [ ./hardware-configuration.nix ];

  networking.hostName = $(nixstr "$hostname");
  system.stateVersion = "$STATE_VERSION";
  nixpkgs.config.allowUnfree = true;

  services.workstation = {
    enable = true;
    user = {
      name = $(nixstr "$username");
      sshKeys = [${ssh_keys}
      ];
    };
    timeZone = $(nixstr "$time_zone");
    locale = $(nixstr "$locale");
  };

  home-manager.users.\${config.services.workstation.user.name} = {
    home.stateVersion = "$STATE_VERSION";
    programs.git = {
      enable = true;
      settings.user = {
        name = $(nixstr "$git_name");
        email = $(nixstr "$git_email");
      };${signing}
    };
  };
}
EOF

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
git -c commit.gpgsign=false commit -q -m "dev server: initial configuration"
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
printf '%s,%s %s\n' "$hostname" "$host" "$(cut -d' ' -f1,2 "$extra/etc/ssh/ssh_host_ed25519_key.pub")" >"$extra/known_hosts"
ssh-keygen -R "$host" >/dev/null 2>&1 || true
ssh-keygen -R "$hostname" >/dev/null 2>&1 || true
if ! cat "$extra/known_hosts" >>~/.ssh/known_hosts 2>/dev/null; then
  gum log --level warn "could not write ~/.ssh/known_hosts; add this line to it:"
  cat "$extra/known_hosts"
fi

git add hardware-configuration.nix
git -c commit.gpgsign=false commit -q -m "dev server: hardware configuration"

remote=(ssh -o BatchMode=yes -o ConnectTimeout=5 -o UserKnownHostsFile="$extra/known_hosts" -o HostKeyAlias="$hostname" "$username@$host")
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

git bundle create -q "$extra/repo.bundle" --all
"${remote[@]}" 'cat >/tmp/dev-server.bundle &&
  git clone -q /tmp/dev-server.bundle ~/dev-server &&
  git -C ~/dev-server remote remove origin &&
  rm /tmp/dev-server.bundle' <"$extra/repo.bundle" || die "could not copy the repository"
info "copied this repository to ~/dev-server on $hostname"

# Laptop SSH config
ssh_entry=$(
  printf 'Host %s\n  HostName %s\n  User %s\n  HostKeyAlias %s\n  ForwardAgent yes\n' \
    "$hostname" "$host" "$username" "$hostname"
  if [ -n "$gpg_key" ]; then
    printf '  RemoteForward /run/user/%s/gnupg/S.gpg-agent %s\n' \
      "$uid" "$(gpgconf --list-dirs agent-extra-socket)"
  fi
  printf '  ExitOnForwardFailure yes\n'
)
if ! grep -qE "^Host[[:space:]]+$hostname([[:space:]]|$)" ~/.ssh/config 2>/dev/null; then
  if [ -w ~/.ssh/config ] || { [ ! -e ~/.ssh/config ] && [ -w ~/.ssh ]; }; then
    if gum confirm "Add 'Host $hostname' to ~/.ssh/config?"; then
      printf '\n%s\n' "$ssh_entry" >>~/.ssh/config
    fi
  else
    gum log --level warn "$HOME/.ssh/config is not writable; add this entry to it:"
    printf '%s\n' "$ssh_entry"
  fi
fi

gum style --border rounded --padding "0 1" "Done. ssh $hostname"
