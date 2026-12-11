# WPA Cleanup Kit: fix the slow Windows restart caused by WPA keys

*Italiano: scarica il kit da qui: [WPA_kit.zip](../../releases/latest/download/WPA_kit.zip). Dentro c'è la guida completa in italiano, `WPA_kit\GUIDE_IT.html`: aprila nel browser dopo aver estratto lo zip.*

A Windows PC that stays on the loading circle for minutes at every start, while the rest of the boot is normal, can have a registry problem: tens or hundreds of thousands of subkeys named `8DEC0AF1-0341-4b93-85CD-72606C2DF94C-7P-n` under `HKLM\SYSTEM\WPA`.

They are left behind by failed KMS activation attempts, typically from an unofficial activator ("KMS reloader") that keeps retrying in the background. At every start Windows locks these keys one by one before it continues, so the start gets slower as they grow. Windows locks them while it runs, so they can only be removed from the Windows Recovery Environment (WinRE).

This kit finds the cause, removes the activator leftovers, makes backups, tests the cleanup on a copy, and guides you through the removal in WinRE. A graphical Assistant explains each step and each question before you answer.

**The kit does not activate Windows or Office.** After the cleanup, a PC that relied on an activator is not activated: enter a genuine product key.

## How to use it

1. Download **[WPA_kit.zip](../../releases/latest/download/WPA_kit.zip)** (latest release; it is under **Assets** on the [Releases](../../releases) page).
   Not "Source code (zip)" and not the green **Code → Download ZIP** button: those give a file named `wpa-cleanup-kit-slow-boot-…zip` with the kit one folder deeper. If you got one of those, unblock it (step 2), extract it, copy the `WPA_kit` folder inside it to `C:\`, then go on from step 4.
2. Right-click the zip → Properties → tick **Unblock** → OK.
3. Extract it to `C:\` so that `C:\WPA_kit\KIT.cmd` exists (the path must have no spaces).
4. Double-click `C:\WPA_kit\KIT.cmd` and click **Yes** on the UAC prompt. The Assistant opens on the right.
5. Run step 1, **Analyze**, first: it only reads. If it says there is nothing to clean, you are done.

The full guide is `WPA_kit\GUIDE.html` (in Italian: `WPA_kit\GUIDE_IT.html`): the 7 steps, the messages of `clean.cmd` in WinRE, and how to go back if something goes wrong.

## The 7 steps

| Step | What it does | Changes |
|---|---|---|
| 1. Analyze | Counts the WPA keys, measures how much they delayed the last start, lists licenses, KMS requests and activator traces, checks BitLocker and WinRE | none |
| 2. Remove KMS activators | Removes activator processes, scheduled tasks, services, licensing-service hooks, files, KMS server settings, KMS licenses and Defender allowances, asking Y/N for each group | yes, with backups |
| 3. Restart and re-check | Restarts and checks that no new KMS requests happen | restart |
| 4. Backup and dry run | Restore point, license store copy, WPA export, full SYSTEM copy, then runs the cleanup on a copy | backups only |
| 5. Clean in WinRE | You run `clean.cmd` in the WinRE command prompt: it deletes only the `8DEC0AF1-…` keys and checks the result | the WPA keys |
| 6. Verify | Keys, start delay, licenses, KMS requests | none |
| 7. Final cleanup | Deletes the kit data folder (and the kit, if you want) | the kit data |

## Safety

- Every step starts only when you click it in the Assistant, and every removal in step 2 is asked Y/N in the terminal, with the answer explained in the Assistant window.
- Before WinRE the kit creates a restore point named "Before WPA cleanup" and copies the SYSTEM registry file.
- `clean.cmd` checks the PC name in the registry it opened, deletes only the keys with the `8DEC0AF1-0341-4b93-85CD-72606C2DF94C-` prefix, and verifies that the main registry branches are unchanged. It is tested on a copy first (step 4).
- Deleting these keys is not a method supported by Microsoft. Use the kit only where the slow start is proven, with the backups made. If BitLocker is on, have the recovery key ready before WinRE.

## Requirements

Windows 11 (full cleanup tested on two PCs, analysis on a third; Windows 10 should work but is not tested), an administrator account, WinRE enabled, about 1 GB of free space. The account password (not the PIN) may be asked in WinRE.

## License

MIT, see [LICENSE](LICENSE). No warranty: you use it at your own risk.
