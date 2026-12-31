# The device tree, and what is different in it

`dtb.img` is our compiled tree, and `dtb.dts` next to it is the same tree as source, decompiled from the blob so it can be read and diffed. It compiles back to the same file.

The base is the device tree of the openATV X-Cyber release, which is the GTX Combo tree that openATV's kernel carries with XCONN's names on it. I compared our tree with the device tree that ships in the openATV 8.0.1 X-Cyber build, kernel 5.15.196, node by node and property by property. Both have 620 nodes, and neither adds or removes one. Ours differs in these places and nothing else. Everything below is quoted from `dtb.dts`.

**The root node.**

```
X-Cyber: model = "XCONN X-CYBER";
 coreelec-dt-id = "sm1_s905x3_xcyber";
Ours: model = "XCONN";
 coreelec-dt-id = "sm1_s905x3_gtcombo";
```

The compatible string is the same in both, `"gtmedia,gtx-combo", "amlogic, g12a"`, and it has to stay. The antenna power driver in this kernel looks for it before it binds, and without it the tuner gets no power and never appears.

**The status LED.**

```
X-Cyber: sys_led { label = "sys_led"; gpios = <0x69 0xb 0x0>; default-state = "off"; retain-state-shutdown; };
Ours: sys_led { label = "sys_led"; gpios = <0x6c 0xb 0x1>; linux,default-trigger = "default-on"; };
```

The third cell of `gpios` changed from 0 to 1, which makes the line active-low on this board. The LED is on by default instead of being left off and held off at shutdown.

**The HDMI and CEC names.**

```
X-Cyber: /amhdmitx/vend_data product_desc = "X-CYBER";
 /aocec vendor_name = "Amlogic", product_desc = "SM1", cec_osd_string = "AML_MBOX";
Ours: /amhdmitx/vend_data product_desc = "XCONN";
 /aocec vendor_name = "XCONN", product_desc = "XCONN", cec_osd_string = "XCONN";
```

These are the names the box gives itself to the television over HDMI and over CEC. `ee_cec` says the same thing in both trees, ours as an empty property and theirs as `<0x1>`.

**The smart card pins.**

```
X-Cyber: enable_pin-gpios = <0x28 0x2d 0x1>; reset_pin-gpios = <0x28 0x30>;
Ours: enable_pin-gpios = <0x6c 0x2d 0x1>; reset_pin-gpios = <0x6c 0xa 0x0>;
```

Both lines sit on the always-on GPIO bank in our tree, and the reset line is pin 10 there. Ours also carries two properties the X-Cyber tree does not: `enable_5v3v_pin-gpios = <0x2b 0x16 0x0>` on the main bank, and `smc0_5v3v_level`, which is on.

**The tuner power value.**

`/dvb-extern` carries `dvb_power_value` in our tree and not in the X-Cyber one. It is a switch with nothing after it, which means on.

**The CPU tables.**

`/cpu_opp_table1`, `/cpu_opp_table2` and `/cpu_opp_table3` carry a phandle in our tree, `<0xd>`, `<0xe>` and `<0xf>`, and none in the X-Cyber tree. All four CPUs point at `cpu_opp_table0` in both trees, so nothing refers to those three. They are also what moves every phandle number after them up by three.

**Everything else in the diff is phandle renumbering** caused by those three phandles. Two things are worth saying explicitly because they are the same in both trees. The wake-up keys are the same eleven keys, byte for byte, so ours does not change them. And `openvfd` is `status = "disabled"` in the X-Cyber tree as well as ours, and neither tree has a `front-panel`, `tm1637` or `fd650` node. The seven segment display is therefore not driven by the kernel in either build.
