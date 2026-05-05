#!/usr/bin/env bash
# fs-diff.sh
# sudo mkdir $(mktemp)=tempdir ; sudo mount -o subvol=/ /dev/mapper/nvme-crypt ${tempdir} ; ./fs-diff.sh
# sudo mkdir $(mktemp)=tempdir ; sudo mount -o subvol=/@HOME /dev/mapper/nvme-crypt ${tempdir} ; ./fs-diff.sh
isDevMounted () { findmnt --source "$1" >/dev/null;} #device only
isPathMounted() { findmnt --target "$1" >/dev/null;} #path   only
isMounted    () { findmnt          "$1" >/dev/null;} #device or path
BUF=""
set -euo pipefail

TARGET="0"

if [ "$1" = -r ]; then
  TARGET="@ROOT"
  echo $TARGET
elif  [ "$1" = -h ]; then
  TARGET="@HOME"
  echo $TARGET
else
  echo "goodbye.."
  exit 1
fi

# === 1 ===
TEMPDIR=$(mktemp -d)
echo "tempdir set..."

#mktemp -d > $TEMPDIR
#sudo mkdir $tempdir

# === 2 ===
sudo mount -o subvol=/ /dev/mapper/nvme-crypt "$TEMPDIR"
echo "mount the whole disk..."
# === 3 ===
OLD_TRANSID=$(sudo btrfs subvolume find-new /"${TEMPDIR}"/${TARGET}-BLANK 9999999)
OLD_TRANSID=${OLD_TRANSID#transid marker was }
BTRFS_OUT="$(sudo btrfs subvolume find-new "/${TEMPDIR}/${TARGET}" "$OLD_TRANSID")"

if  [ "$1" = -h ]; then
  FORMATTED=`echo "$BTRFS_OUT" | sed '$d' | cut -f17- -d' ' | cut -f2- -d'/' | sort | uniq`
else
  FORMATTED=`echo "$BTRFS_OUT" | sed '$d' | cut -f17- -d' ' | sort | uniq`
fi
echo "$FORMATTED" |
while read path; do
  if [ "$1" = -r ]; then
    path="/$path"
  fi
  TEMP_PATH = $path
  if [ "$1" = -h ]; then
    TEMP_PATH="/home/egor/$path"
  else
    TEMP_PATH="/home/egor/$path"
  fi

  if [ -L "$TEMP_PATH" ]; then
    : # The path is a symbolic link, so is probably handled by NixOS already
  elif [ -d "$TEMP_PATH" ]; then
    : # The path is a directory, ignore
  elif isMounted "$TEMP_PATH"; then
    : # bind mount
  else
    echo "$path"
  fi
done
sudo umount "$TEMPDIR"