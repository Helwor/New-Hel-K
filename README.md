# New-Hel-K

QUICK GUIDE

Hel-K is now Stand Alone !

Hel-K has now a ftp server ! After installation user can do ingame /helkupdate or /helkupdateforce for a clean install !

It now auto disable when non Zero-K mod are detected.

Create a new folder folder in your game install to receive Hel-K.

You can either directly copy/paste all the files in the Hel-K folder and then copy the -helk_launcher.lua in LuaUI/Widgets or put only Hel-K_Update.bat (or Hel-K_Update.sh for Linux) in it and run it.

To stay up to date, use the script at all time, to make life easier. I update the repo very often.

The script keep a copy of all the files it modifies, renaming them with .backup1 or .removed1

Once you copied/updated the files:

- In the ingame menu check "Show Advanced Settings" in Settings/Misc

- a button "Local Widget Config" should appear, click on it, enable both options in the window appearing.

- do /luaui reload ingame to reload every widgets and the ui system

- ALT + F11 show the widgets list, allow you to enable/disable desired widgets. Though make sure to not disable 

non-end user widget, if you're unsure, better not disable it (Read Description).

- join #hel-k room in lobby to discuss about hel-k and get in touch when new files are updated


Warning: 

- if you watch old replays, hel-k may crash the UI or work bad. In such case, you can rename temporarily the 

-helk_launcher.bat in your LuaUI/Widgets to disable Hel-K, then do /luaui reload ingame.
