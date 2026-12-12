# Divine Divinity setup

## Automated setup

1. Download [Setup-DivineDivinity.ps1](Setup-DivineDivinity.ps1) into the game folder containing `div.exe`, `configtool.exe`, and `config.div`.
2. Open PowerShell in that folder and run:

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\Setup-DivineDivinity.ps1
   ```

3. Approve the administrator prompt. The script downloads dgVoodoo2 2.87.6, installs the 32-bit files, enables Force vSync, sets compatibility and game options, and creates `DD.cmd`.

The script backs up replaced files and prior compatibility values under `.setup-backup`. It only changes the compatibility entry for this folder's `div.exe`, enables Force vSync and otherwise preserves dgVoodoo settings, and leaves optional scaling unchanged. `configtool.exe` may launch the game once when it applies its settings; close it and use `DD.cmd` for subsequent launches. If the script cannot identify the configuration controls, it stops with an error instead of claiming setup succeeded.

To optionally sharpen visuals after setup, open `dgVoodooCpl.exe` → **DirectX** and set **Resolution** to `2x`, `3x`, or `4x`. Use `2x` for a 1080p monitor; avoid choosing a specific monitor resolution.

## Manual setup

## 1. Set compatibility and DPI options

- In Registry Editor, open `HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers` and delete both entries for Divine Divinity.
- In the game folder, right-click `div.exe` → **Properties** → **Compatibility**:
  - Uncheck **Run this program in compatibility mode for**.
  - Check **Disable full-screen optimizations**.
  - Keep **Run this program as an administrator** checked.
- Select **Change high DPI settings**, clear every checkbox, and click **OK**.

## 2. Install dgVoodoo2

- [Download dgVoodoo2 2.87.6](https://github.com/dege-diosg/dgVoodoo2/releases/download/2.87.6/dgVoodoo2_87_6.zip).
- Extract `dgVoodoo.conf` and `dgVoodooCpl.exe` from the archive, along with all files in `MS\x86`, into the game folder.
- Run `dgVoodooCpl.exe` and open **DirectX** → **Miscellaneous**. Check **Force vSync**. Leave the other defaults unchanged, especially **Fast video memory access** (keep it unchecked). Unchecking **dgVoodoo Watermark** is optional.

## 3. Configure the game

- Run `configtool.exe`, select **Direct 3D**, and set the resolution to `1280 x 720`.
- Enable **Smoothness** and leave **AlphaBit** disabled.

## 4. Launch on one CPU thread

- In the game folder, create a text file named `DD.cmd` (make sure its extension is `.cmd`). Add:

  ```cmd
  start /affinity 2 div.exe
  ```

- Save the file and always launch the game with `DD.cmd`. Create a desktop shortcut to it or update your existing shortcut.

## Optional: Sharpen the visuals

- In `dgVoodooCpl.exe` → **DirectX**, set **Resolution** to `2x`, `3x`, or `4x` based on your hardware. Use `2x` for a 1080p monitor.
- Avoid choosing `1080p` or another specific monitor resolution; these options reduce image quality.

## Reference

- [GOG forum guide](https://www.gog.com/forum/divinity_series/divine_divinity_smooth_fps_using_dgvoodoo_2_guide/page1)
- [dgVoodoo2 GitHub repository](https://github.com/dege-diosg/dgVoodoo2)
