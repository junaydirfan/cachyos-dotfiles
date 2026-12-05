#!/usr/bin/env python3
"""Runs cava and sends each frame of bar heights to the Glance widget.

Usage: cava.py <websocket url> <bars> <max height>
cava sleeps while nothing is playing, so silent desktops get no frames.
"""
import asyncio
import sys

import websockets

CONFIG = """
[general]
framerate = 30
bars = {bars}
autosens = 1
sleep_timer = 3
[output]
method = raw
raw_target = /dev/stdout
data_format = ascii
ascii_max_range = {height}
channels = mono
mono_option = average
[smoothing]
noise_reduction = 40
"""


async def main(url: str, bars: int, height: int) -> None:
    cava = await asyncio.create_subprocess_exec(
        "cava", "-p", "/dev/stdin",
        stdin=asyncio.subprocess.PIPE, stdout=asyncio.subprocess.PIPE)
    cava.stdin.write(CONFIG.format(bars=bars, height=height).encode())
    cava.stdin.close()
    try:
        async with websockets.connect(url) as ws:
            async for line in cava.stdout:
                await ws.send(line.decode().strip())
    except websockets.ConnectionClosed:
        pass
    finally:
        # The widget closed the socket or went away: don't leave cava running.
        cava.kill()


if __name__ == "__main__":
    asyncio.run(main(sys.argv[1], int(sys.argv[2]), int(sys.argv[3])))
