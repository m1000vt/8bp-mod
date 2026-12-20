# 8BP Mod (base)

Base de tweak iOS para 8 Ball Pool `56.36.1` (arm64).

## O que tem
- Menu flutuante (toggle "Long Lines") injetado via Substrate
- `Tweak.xm` pronto pra receber hooks reais
- `frida_find_guidelines.js` pra mapear métodos de guideline na versão
- Workflow GitHub Actions (Theos/macOS)

## O que falta pra ficar "funcional"
Mapear o método real que controla guideline/trajectory na 56.36.1 e hookar.
Strings úteis no binário: `showWideGuidelineSetting`, `showCueBallTrajectorySetting`, `gameplayGuidelines`, `guidelineRange`, `u_guidelineLength`, `CueBallTrajectory`, `WideGuideline`.

## Build
Push pro GitHub com Actions, ou local com Theos:
```bash
make package FINALPACKAGE=1
```

## Injetar no IPA (sem jailbreak)
- compila `.dylib` do tweak
- injeta no `pool` com `ldid`/`insert_dylib` e assina no eSign
