#!/bin/bash
# SPDX-FileCopyrightText: 2026 TheRudiCraft
# SPDX-License-Identifier: GPL-3.0-only
# Additional terms: LICENSE-ADDITIONAL-TERMS.md

# Baut die Prüfung auf Linux. MLX und mlx-swift-lm sind für Apple gemacht, deshalb bekommen hier
# Kopien davon kleine Ergänzungen aus linux/. Die App nimmt die unveränderten Pakete.
# Braucht libopenblas-dev, liblapacke-dev und gfortran.
set -euo pipefail
cd "$(dirname "$0")"
export SPM_CUDA=0

if [ ! -d Packages/mlx-swift ]; then
  swift package edit mlx-swift
  cd Packages/mlx-swift
  sed -i -E '/"mlx-c\/mlx\/c\/fast.cpp"/d; /^ *"(MLXFast|MLXFastKernel).swift",$/d' Package.swift
  sed -i 's/^#if os(macOS) || os(iOS)/#if os(Linux) || os(macOS) || os(iOS)/' Source/MLX/MLXFastKernel.swift
  cp ../../linux/MLX+Linux.swift Source/MLX/
  cd ../..
fi
if [ ! -d Packages/mlx-swift-lm ]; then
  swift package edit mlx-swift-lm
  cd Packages/mlx-swift-lm
  cp ../../linux/MLXLMCommon+Linux.swift Libraries/MLXLMCommon/Linux/
  find Libraries/MLXVLM -name '*.swift' -delete
  cp ../../linux/MLXVLM+Linux.swift Libraries/MLXVLM/
  perl -0pi -e 's/(\.target\(\s*name: "MLXVLM",\s*dependencies: \[)/$1 "MLXLLM",/' Package.swift
  grep -q '\[ "MLXLLM",' Package.swift
  cd ../..
fi
swift build -c release "$@"
