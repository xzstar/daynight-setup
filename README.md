# DayNight

DayNight is a macOS menu bar app that keeps your Mac awake on a daily schedule and restores normal sleep afterward. It runs on macOS 13 or later on Apple silicon and Intel Macs.

## Install

1. [Download DayNight.pkg](https://github.com/xzstar/daynight-setup/releases/latest/download/DayNight.pkg).
2. Open the package and approve the installation with an administrator account. The package is unsigned and has no Apple notarization.
3. Open DayNight from Applications. You can reopen its settings from the sunrise icon in the menu bar.

## Set a schedule

Enter the start and end times in 24-hour format and click **Save Schedule**. Saving requires administrator approval. To run across midnight, enter an end time earlier than the start time.

The default schedule keeps the Mac awake from **07:50 to 23:00**, with a scheduled wake at **07:55** and a backup wake at **08:00**. Wake times update when you change the schedule. The current wake times are shown in the settings window.

A system service applies the schedule even after you quit the menu bar app. It disables system sleep during the scheduled window and restores sleep at the end. If the lid is closed when the window ends, the service requests immediate sleep. DayNight also updates the Mac’s repeating power-event schedule.

The interface follows your macOS language preferences. It supports English, Simplified and Traditional Chinese, Japanese, French, Spanish, and Portuguese. When none of your preferred languages are supported, the app uses English.

## Build from source

With the macOS SDK and Swift toolchain installed, run:

```sh
./build.sh
```

The installer is written to `dist/DayNight.pkg`.

## 中文快速上手

[下载安装包](https://github.com/xzstar/daynight-setup/releases/latest/download/DayNight.pkg)后，双击安装并完成管理员授权，再从「应用程序」打开「日夜电源」。也可以点菜单栏的日出图标打开设置。

输入「开始保持唤醒」和「恢复系统睡眠」的时间，再点「保存时间」。默认时段为 **07:50–23:00**。结束时间早于开始时间时，时段会跨午夜。退出应用后，后台服务仍会按计划执行。
