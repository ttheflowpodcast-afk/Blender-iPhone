// SPDX-License-Identifier: GPL-3.0-or-later
// Exercise the port's event payloads through Blender's actual GHOST queue.
#include "GHOST_EventManager.hh"
#include "GHOST_EventTouch.hh"
#include "GHOST_EventTrackpad.hh"
#include <cassert>
#include <cstdio>
#include <memory>

class Receiver final : public GHOST_IEventConsumer {
 public:
  int received = 0;

  bool processEvent(const GHOST_IEvent *event) override
  {
    assert(event->getTime() == 40u + received);
    if (received == 0) {
      assert(event->getType() == GHOST_kEventTouch);
      const auto &touch = *static_cast<const GHOST_TEventTouchData *>(event->getData());
      assert(touch.subtype == GHOST_kTouchEventEdgeSwipeInLeft);
      assert(touch.x == 0 && touch.y == 421 && touch.numFingers == 1);
    }
    else {
      assert(event->getType() == GHOST_kEventTrackpad);
      const auto &pad = *static_cast<const GHOST_TEventTrackpadData *>(event->getData());
      assert(pad.subtype == GHOST_kTrackpadEventScroll);
      assert(pad.x == 210 && pad.y == 112 && pad.numFingers == 2);
      assert(pad.deltaX == -24 && pad.deltaY == 12 && !pad.isDirectionInverted);
    }
    ++received;
    return true;
  }
};

int main()
{
  GHOST_EventManager events;
  auto *receiver = new Receiver();  // Owned by GHOST_EventManager.
  events.addConsumer(receiver);
  events.pushEvent(std::make_unique<GHOST_EventTouch>(
      40, nullptr, GHOST_kTouchEventEdgeSwipeInLeft, 0, 421));
  events.pushEvent(std::make_unique<GHOST_EventTrackpad>(
      41, nullptr, GHOST_kTrackpadEventScroll, 210, 112, -24, 12, false, 2));
  assert(events.getNumEvents() == 2);
  events.dispatchEvents();
  assert(events.getNumEvents() == 0 && receiver->received == 2);
  std::puts("GHOST_EVENTS_PASS");
}
