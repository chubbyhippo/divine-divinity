# Divine Divinity setup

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
- Run `dgVoodooCpl.exe` and open the **DirectX** tab. Leave the defaults unchanged, especially **Fast video memory access** (keep it unchecked). Unchecking **dgVoodoo Watermark** is optional.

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
