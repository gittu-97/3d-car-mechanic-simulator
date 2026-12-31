# Car Mechanic & Driving Simulator

First-person game for Windows, made with Godot 4.8: repair cars by hand in your garage, earn money with jobs, and drive
through a city in the style of New York with traffic, weather, day and night. A tunnel south of the avenue leads to an endless
desert road, where you have to find food, water, fuel and spare parts.

![The desert road](docs/desert_road.jpg)

![The town before and the city now](docs/city_before_after.jpg)

## Set up on a new PC

Needs Windows 10 or 11, a graphics chip with Vulkan and about 1 GB of free space.

1. Install Git and Godot. Run these one after another in PowerShell, then **close PowerShell and open it again**:

   ```powershell
   winget install --id Git.Git -e
   ```

   ```powershell
   winget install --id GodotEngine.GodotEngine -e --version 4.8
   ```

2. Download the project:

   ```powershell
   git clone https://github.com/gittu-97/3d-car-mechanic-simulator C:\CarDesigner
   ```

3. Double-click `C:\CarDesigner\play.cmd`. The first start takes about a minute, because Godot prepares the pictures and models.

Nothing else has to be downloaded; all models and textures are in this repository.

To make a standalone .exe that runs without Godot, see [Building the standalone .exe](DEVELOPMENT.md#building-the-standalone-exe).

## Work on it with Claude Code

1. Install the Claude app and sign in with your account:

   ```powershell
   winget install --id Anthropic.Claude -e
   ```

2. Open the **Code** tab, choose the folder `C:\CarDesigner` and write what you want changed. Claude reads `CLAUDE.md` (your rules)
   and should read `DEVELOPMENT.md` (how everything works, what is done, known issues) before larger changes.
3. Set the name for commits once per PC, in the project folder. This address keeps the real one private:

   ```powershell
   git -C C:\CarDesigner config user.name "gittu-97"
   ```

   ```powershell
   git -C C:\CarDesigner config user.email "165410417+gittu-97@users.noreply.github.com"
   ```

4. At the first push a browser window opens: sign in to GitHub there.

Conversations with Claude Code stay on the PC where they took place. The code and the documents carry over.

### Using two PCs

Get the latest version **before** you start on either PC, and push when you are done:

```powershell
git -C C:\CarDesigner pull
```

## Take your saved game along

Saved games are private and not part of this repository. To continue yours, close the game on both PCs and copy `savegame.json`
and `settings.cfg` with a USB stick or cloud drive. Paste this into the address bar of the Explorer to find the folder
(on the new PC it exists after the first start):

```
%APPDATA%\Godot\app_userdata\Car Mechanic & Driving Simulator
```

## More

- [DEVELOPMENT.md](DEVELOPMENT.md): controls, architecture, tests, known issues
- [docs/CAR_CREDITS.md](docs/CAR_CREDITS.md), [docs/ASSET_LIST.md](docs/ASSET_LIST.md): authors and licences. The car models are by Daniel Zhabotinsky (CC BY 4.0)
