// React Native: a FlatList of 100,000 rows in three columns, scrolled as bench.nim's "list" scene
// (common.h): 8 points a frame for 600 frames after a second at rest, a step on each of the
// display's frames (requestAnimationFrame). JavaScript cannot read its process's processor time
// or memory, so it marks the scroll's start and end in the log and the process is read from
// outside, as any Android app's:
//
//   adb logcat -s ReactNativeJS        # RetroBench start / RetroBench end {startupMs}
//   adb shell cat /proc/$(adb shell pidof net.foxoman.retrobench)/stat     # utime, stime (14, 15)
//   adb shell grep VmHWM /proc/$(adb shell pidof net.foxoman.retrobench)/status
//
// The processor's time a frame: (utime + stime at the end - at the start) / 600, in clock ticks
// of 10 ms. `npx @react-native-community/cli init RetroBench` with this file as its App.tsx; a
// release build (`npx react-native run-android --mode release`), Hermes as it comes.
import React, { useEffect, useRef } from 'react';
import { FlatList, Text, View } from 'react-native';

const ROWS = 100000, FRAMES = 600, STEP = 8, ROW = 20;
const started = global.performance.now();   // (the bundle's start: the process began a little before)
const data = Array.from({ length: ROWS }, (_, i) => i);
const two = (n: number) => (n < 10 ? '0' : '') + n;

function Row({ i }: { i: number }) {
  return (
    <View style={{ flexDirection: 'row', height: ROW }}>
      <Text style={{ width: 90 }}>{'12:' + two(Math.floor(i / 60) % 60) + ':' + two(i % 60)}</Text>
      <Text style={{ width: 60 }}>{i % 7 === 0 ? 'WARN' : 'INFO'}</Text>
      <Text style={{ flex: 1 }}>{'Request ' + i + ' served in ' + (i % 97) + ' ms'}</Text>
    </View>
  );
}

export default function App() {
  const list = useRef<FlatList<number>>(null);
  useEffect(() => {
    let n = 0, y = 0;
    requestAnimationFrame(() => {
      const startupMs = Math.round(global.performance.now() - started);
      setTimeout(() => {
        console.log('RetroBench start');
        const step = () => {
          y += STEP;
          list.current?.scrollToOffset({ offset: y, animated: false });
          if (++n < FRAMES) requestAnimationFrame(step);
          else console.log('RetroBench end {"kit":"React Native","scene":"list","startupMs":' + startupMs + '}');
        };
        requestAnimationFrame(step);
      }, 1000);
    });
  }, []);
  return (
    <FlatList
      ref={list}
      data={data}
      keyExtractor={(i) => String(i)}
      renderItem={({ item }) => <Row i={item} />}
      getItemLayout={(_, i) => ({ length: ROW, offset: ROW * i, index: i })}
      initialNumToRender={40}
    />
  );
}
