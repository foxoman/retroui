/* Game controllers on macOS and iOS (Game Controller: Xbox's, PlayStation's, Switch's, MFi pads)
 * for retroui/game's `pad`: each one's buttons in the order of the web's standard gamepad -- A B X
 * Y, the bumpers, the triggers, back (options) and start (menu), the sticks pressed, up down left
 * right, the home button --, bit 31 when there is one; its sticks -1..1 with y down, its triggers
 * 0..1. How many slots were filled. */

#import <Foundation/Foundation.h>
#import <GameController/GameController.h>
#include <stdint.h>
#include <string.h>

int retro_apple_pads(uint32_t *buttons, float *axes, int most) {
  int n = 0;
  @autoreleasepool {
    NSArray<GCController *> *cs = [GCController controllers];
    for (int i = 0; i < most; i++) {
      uint32_t b = 0;
      float a[6] = {0, 0, 0, 0, 0, 0};
      GCExtendedGamepad *g = i < (int)cs.count ? cs[i].extendedGamepad : nil;
      if (g) {
        b = 0x80000000u;
#define BIT(cond, k) if (cond) b |= 1u << (k)
        BIT(g.buttonA.pressed, 0);
        BIT(g.buttonB.pressed, 1);
        BIT(g.buttonX.pressed, 2);
        BIT(g.buttonY.pressed, 3);
        BIT(g.leftShoulder.pressed, 4);
        BIT(g.rightShoulder.pressed, 5);
        BIT(g.leftTrigger.pressed, 6);
        BIT(g.rightTrigger.pressed, 7);
        if (@available(macOS 10.15, iOS 13.0, tvOS 13.0, *)) {
          BIT(g.buttonOptions != nil && g.buttonOptions.pressed, 8);
          BIT(g.buttonMenu.pressed, 9);
        }
        if (@available(macOS 10.14.1, iOS 12.1, tvOS 12.1, *)) {
          BIT(g.leftThumbstickButton != nil && g.leftThumbstickButton.pressed, 10);
          BIT(g.rightThumbstickButton != nil && g.rightThumbstickButton.pressed, 11);
        }
        BIT(g.dpad.up.pressed, 12);
        BIT(g.dpad.down.pressed, 13);
        BIT(g.dpad.left.pressed, 14);
        BIT(g.dpad.right.pressed, 15);
        if (@available(macOS 11.0, iOS 14.0, tvOS 14.0, *)) {
          BIT(g.buttonHome != nil && g.buttonHome.pressed, 16);
        }
#undef BIT
        a[0] = g.leftThumbstick.xAxis.value;
        a[1] = -g.leftThumbstick.yAxis.value;      /* (up is +1 here: down, as the screen's y) */
        a[2] = g.rightThumbstick.xAxis.value;
        a[3] = -g.rightThumbstick.yAxis.value;
        a[4] = g.leftTrigger.value;
        a[5] = g.rightTrigger.value;
        n = i + 1;
      }
      buttons[i] = b;
      memcpy(axes + i * 6, a, sizeof a);
    }
  }
  return n;
}
