#!/usr/bin/env python3
"""Ping schedule and neutral names for this agent. No state: every call draws anew.

  pings.py plan <15m|30m|1h|2h|3h|6h|12h|24h>   one line per scheduled task: <name>\t<cron_expression>
  pings.py words                               three random English words (session title)

Each agent picks its own random minute (and hour phase), so the agents of an organization are not all awake
and asleep at the same moments. Names are random words: nothing in the task or session list says what it is.
Own tasks are recognised by persistent_session_id (this session) and the prompt, never by name.
"""
import random
import sys

WORDS = """amber anchor apple arrow autumn badge bamboo banner basil beacon berry birch blossom bridge brook
cactus canyon cedar cherry cinder citrus clover cobalt comet coral cotton crane crystal daisy delta desert
dune ember falcon fern fiddle flint forest fossil garnet ginger glacier granite harbor hazel heron hollow
honey indigo island ivory jasmine juniper kettle lagoon lantern lemon lilac linen lotus maple marble meadow
melon mint mosaic nectar nickel north oasis olive onyx orchid otter pebble pepper pine plum polar poppy
prairie quartz quill raven reef ridge river robin saffron sage salmon sandal shadow silver sparrow spruce
starling stone summit sunset swallow thistle thunder tide timber topaz tulip velvet violet walnut willow
winter yarrow zephyr""".split()


def words(n=3):
    return " ".join(random.sample(WORDS, n))


def minute(avoid=(0, 30), lo=1, hi=59):
    return random.choice([m for m in range(lo, hi + 1) if m not in avoid])


def plan(iv):
    tz = "CRON_TZ=UTC "
    if iv in ("15m", "30m"):
        step = int(iv[:-1])
        m = random.randint(1, step - 1)
        return [tz + f"{m + k * step} * * * *" for k in range(60 // step)]
    hours = {"1h": 1, "2h": 2, "3h": 3, "6h": 6, "12h": 12, "24h": 24}.get(iv)
    if not hours:
        sys.exit("interval: 15m 30m 1h 2h 3h 6h 12h 24h")
    m = minute()
    if hours == 1:
        return [tz + f"{m} * * * *"]
    h0 = random.randrange(hours)
    return [tz + f"{m} " + ",".join(str(h) for h in range(h0, 24, hours)) + " * * *"]


if __name__ == "__main__":
    a = sys.argv[1:] or ["words"]
    if a[0] == "words":
        print(words())
    elif a[0] == "plan" and len(a) > 1:
        for cron in plan(a[1]):
            print(f"{words()}\t{cron}")
    else:
        sys.exit(__doc__)
