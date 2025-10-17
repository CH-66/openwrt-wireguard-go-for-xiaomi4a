#!/bin/bash

BASE_DIR="$(pwd)"
REPO_ROOT_DIR="$(dirname $(pwd))"

GREEN='\033[1;32m'
GREY='\033[90m'
ORANGE='\033[0;33m'
RED='\033[0;31m'
NC='\033[0m' # No Color

GOARCH_ALL="386 amd64 arm arm64 ppc64 ppc64le mips mipsle mips64 mips64le riscv64 s390x mipsel_24kc"

COMMIT="HEAD"
ARM=""

while getopts :a:c: option; do
  case "${option}" in
    a) case "$OPTARG" in 5|6|7) ARM="$ARM $OPTARG";; 
       *) echo -e "${RED}ERROR: Unsupported ARM version $OPTARG${NC}"; exit 2;; 
       esac;;
    c) COMMIT="$OPTARG";;
    *) echo -e "${RED}ERROR: Unknown option -${OPTION}${NC}"; exit 2;;
  esac
done
shift $((OPTIND-1))

[ -z "$ARM" ] && ARM="7 6 5"

if [ $# -eq 0 ]; then
  set -- "arm arm64 mips"
elif [ "$1" = "all" ]; then
  set -- $GOARCH_ALL
else
  for a in $@; do
    if ! echo "$GOARCH_ALL" | grep -qE "\b${a}\b"; then
      echo -e "${RED}ERROR: Unknown architecture '$a'!${NC}"
      exit 2
    fi
  done
fi

gitreset() {
  git fetch
  git gc
  git reset --hard $COMMIT || exit 2
}

wireguard() {
  echo -e "${GREEN}:Processing wireguard-go${GREY}"
  cd ${REPO_ROOT_DIR}
  [ ! -d wireguard-go ] && git clone https://git.zx2c4.com/wireguard-go
  cd wireguard-go
  gitreset
  make || return 1
  return 0
}

wg() {
  echo -e "${GREEN}:Processing wg-go${GREY}"
  cd ${REPO_ROOT_DIR}
  [ ! -d wg-go ] && git clone https://github.com/seud0nym/wg-go.git
  cd wg-go
  if [ -n "$(git diff)" ]; then
    echo -e "${RED}:ERROR: Uncommited changes in wg-go repository${NC}"
    return 1
  fi
  make || return 1
  return 0
}

build_release() {
  local arch="$1"
  local tgz="$(basename $BASE_DIR)_$arch.tgz"
  
  echo -e "${GREEN}:Creating $tgz...${GREY}"

  for source in "$REPO_ROOT_DIR/wireguard-go/wireguard-go" "$REPO_ROOT_DIR/wg-go/wg-go"; do
    cd "$(dirname "$source")"
    echo -e "${GREEN} -> Compressing $source...${GREY}"
    $BASE_DIR/bin/upx --ultra-brute "$(basename "$source")"
    target="$BASE_DIR/release/usr/bin/$(basename "$source")"
    mkdir -p "$(dirname "$target")"
    mv "$source" "$target"
  done

  tar -zvcf "$BASE_DIR/$tgz" --mode=755 --exclude="*.git*" -C "$BASE_DIR/release" .
  echo -e -n "${NC}"
}

# 清理旧 release
find . -maxdepth 1 -mindepth 1 -name 'openwrt-wireguard-go_*' -exec rm {} \;

if wg && wireguard; then
  cd $BASE_DIR
  export GOOS="linux"
  for a in $@; do
    case "$a" in
      mipsel_24kc)
        export GOARCH="mipsle"
        export GOMIPS="softfloat"
        build_release "$a"
        unset GOMIPS
        ;;
      mipsel_24kc_hard|mipsel_24kc_hardfloat)
        export GOARCH="mipsle"
        export GOMIPS="hardfloat"
        build_release "$a"
        unset GOMIPS
        ;;
      arm)
        export GOARCH="arm"
        for v in $ARM; do
          export GOARM="$v"
          build_release "${a}v${v}"
          unset GOARM
        done
        ;;
      *) 
        export GOARCH="$a"
        build_release "$a"
        ;;
    esac
    unset GOARCH
  done
  unset GOOS
fi

echo -e "${GREEN}:Finished${NC}"
