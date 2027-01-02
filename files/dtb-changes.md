# The device tree, and what is different in it

`dtb.img` is our compiled tree, and `dtb.dts` next to it is the same tree as source, decompiled from the blob so it can be read and diffed. It compiles back to the same file.

The base is the GTX Combo tree that openATV's kernel carries, which is also the base of the X-Cyber tree. Compared with the X-Cyber tree in the openATV X-Cyber release, ours differs in these places and nothing else. Everything below is quoted from `dtb.dts`.

**The root node.**

```
X-Cyber:   model = "XCONN X-CYBER";
           coreelec-dt-id = "sm1_s905x3_xcyber";
           compatible = "xconn,x-cyber", "gtmedia,gtx-combo", "amlogic, g12a";
Ours:      model = "XCONN";
           coreelec-dt-id = "sm1_s905x3_gtcombo";
           compatible = "gtmedia,gtx-combo", "amlogic, g12a";
```

`gtmedia,gtx-combo` has to stay in the compatible string. The antenna power driver in this kernel looks for it before it binds, and without it the tuner gets no power and never appears.

**The wake-up keys.**

```
X-Cyber:   ir_wakeup_key { key_num = <13>; ... }
Ours:      ir_wakeup_key { key_num = <11>; ... }
```

The two keys we removed are the XCONN remote at NEC 0x449b (`0xf40b9b44`) and a second entry at address 0x03fc (`0xee11fc03`). The eleven that remain are for other handsets; this receiver's own power key is not in this table.

**The CPU supply.**

```
X-Cyber:   cpu-supply = <0xd>;
Ours:      cpu-supply = <0x10>;
```

The same change in each of the four OPP table entries: the VDDCPU regulator the GTX Combo tree uses.

**The status LED.**

```
X-Cyber:   sys_led { label = "sys_led"; gpios = <0x69 0xb 0x0>; default-state = "off"; retain-state-shutdown; };
Ours:      sys_led { label = "sys_led"; gpios = <0x6c 0xb 0x1>; linux,default-trigger = "default-on"; };
```

The GPIO controller's phandle moved because of the supply change above, and the third cell changed from 0 to 1, which makes the line active-low on this board. The LED is on by default instead of being left off and held off at shutdown.

**Everything else in the diff is phandle renumbering** caused by the supply and LED changes. Two things are worth saying explicitly because they are the same in both trees: `openvfd` is `status = "disabled"` in the X-Cyber tree as well as ours, and neither tree has a `front-panel`, `tm1637` or `fd650` node. The seven segment display is therefore not driven by the kernel in either build.
