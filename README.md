# Direct Messages

An addon which adds discord-style DMs for whispers.

<img width="610" height="401" alt="image" src="https://github.com/user-attachments/assets/e69efd2b-a8f4-4e55-a68e-115ab4f97763" />

Credit to Dehling's BetterBars for the color selector and Michael for the escape menu integration.

### Custom Avatars
Entirely optional, but you can assign images to people in your whispers tab as an avatar. You can also use any of the in-game emotes for this purpose.

Place an image in `.data/avatars` and run `sync_avatars.bat`

Requires external code use for generating the image avatars. You can edit them in manually too, but it's just easier to run `sync_avatars.bat` / `lib/sync_avatars.ps1`. It runs entirely offline and just generates thumbnails from the images in .data/avatars and updates the index for them.

Also optionally integrates with Woof/Mazrim's local marks, if you have those installed.
