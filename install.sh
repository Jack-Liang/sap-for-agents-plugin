#!/usr/bin/env bash
# 安装 sap-for-agents skill 到任意支持 Agent Skills 的工具的 skills 目录(软链方式)。
# 用法: ./install.sh [目标 skills 目录]     不带参数默认 ~/.agents/skills
# 更新: 在本仓库 git pull,软链立即生效。
set -euo pipefail

SRC="$(cd "$(dirname "$0")" && pwd)/skills/sap-for-agents"
DEST="${1:-$HOME/.agents/skills}"
TARGET="$DEST/sap-for-agents"

[ -d "$SRC" ] || { echo "错误: 找不到 skill 目录 $SRC" >&2; exit 1; }

mkdir -p "$DEST"
if [ -e "$TARGET" ] || [ -L "$TARGET" ]; then
  echo "已存在 $TARGET,跳过(如需重装请先删除它)" >&2
  exit 1
fi

ln -s "$SRC" "$TARGET"
echo "已软链: $TARGET -> $SRC"
