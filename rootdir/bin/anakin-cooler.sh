#!/vendor/bin/sh
# AeroActive Cooler support.
# - When the accessory detector reports the cooler (ec_hid gDongleType 1),
#   switch the USB controller to cooler mode (Inbox_enable=1: USB3803 hub +
#   host) so the cooler's HID controller enumerates; switch back when removed.
# - When the controller appears (/sys/class/leds/aura_inbox), apply the saved
#   fan level and light.
DT=/sys/class/ec_hid/dongle/device/gDongleType
EN=/sys/bus/platform/devices/a600000.ssusb/Inbox_enable
N=/sys/class/leds/aura_inbox
was=0
while true; do
    type=$(cat "$DT" 2>/dev/null)
    mode=$(cat "$EN" 2>/dev/null)
    if [ "$type" = 1 ] && [ "$mode" != 1 ]; then
        echo 1 > "$EN"
    elif [ "$type" != 1 ] && [ "$mode" = 1 ]; then
        echo 0 > "$EN"
    fi
    if [ -e "$N/fan_enable" ]; then
        if [ "$was" = 0 ]; then
            sleep 2   # let the controller finish enumerating
            lvl=$(getprop persist.vendor.anakin.fan.level)
            case "$lvl" in
                0|1|2|3|4) echo "$lvl" > "$N/inbox_user_type" ;;
                5) echo 255 > "$N/fan_rpm"; echo 1 > "$N/fan_enable" ;;
            esac
            if [ "$(getprop persist.vendor.anakin.cooler.light)" = 1 ]; then
                echo "$(getprop persist.vendor.anakin.aura.r 255)" > "$N/red_pwm"
                echo "$(getprop persist.vendor.anakin.aura.g 0)" > "$N/green_pwm"
                echo "$(getprop persist.vendor.anakin.aura.b 0)" > "$N/blue_pwm"
                echo "$(getprop persist.vendor.anakin.aura.mode 1)" > "$N/mode"
                echo 1 > "$N/apply"
            elif [ "$(getprop persist.vendor.anakin.cooler.light)" = 0 ]; then
                echo 0 > "$N/mode"; echo 1 > "$N/apply"
            fi
            was=1
        fi
    else
        was=0
    fi
    sleep 2
done
