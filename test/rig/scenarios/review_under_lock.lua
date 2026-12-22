-- KOReader can wait for a gesture before it wakes up for good. The review card waits as well, whatever the sleep screen
-- was, and is then laid out for the screen that the reader sees.
--@variants disable cover
--@settings { ["screensaver_type"] = os.getenv("FD_VARIANT"), ["screensaver_show_message"] = false, ["screensaver_delay"] = "gesture" }
--@settings { ["floatingdictionary_wordreview_on_resume"] = true, ["floatingdictionary_wordreview_source_mode"] = "random" }
return function(t)
    local UIManager = require("ui/uimanager")
    t:ui().gestures.gestures["tap_right_bottom_corner"] = { exit_screensaver = true }
    local function review()
        return (t:plugin().review_popup_stack or {})[1]
    end
    local function sleep_and_wake()
        UIManager.event_handlers.Suspend()
        t:wait(1.2)
        UIManager.event_handlers.Resume()
        t:wait(2.5)
    end
    sleep_and_wake()
    t:shot("locked")
    t:check(not review(), "no review card while KOReader waits for the gesture")
    t:broadcast("ExitScreensaver")
    t:wait(2.5)
    t:shot("unlocked")
    t:check(review() and t:top() == review(), "it comes up once KOReader is awake")
    t:tap(536, 60)
    t:eq(t:n_windows(), 1, "and can be closed as usual")

    -- asleep again before the gesture came
    sleep_and_wake()
    t:check(t:plugin().pending_word_review_task, "the card is waiting")
    UIManager.event_handlers.Suspend()
    t:wait(1.2)
    t:eq(t:plugin().pending_word_review_task, nil, "but not while the reader sleeps")
    UIManager.event_handlers.Resume()
    t:wait(2.5)
    t:check(not review(), "none after sleeping twice")
    t:broadcast("ExitScreensaver")
    t:wait(2.5)
    t:check(review(), "but one after the gesture")
    t:eq(t:n_windows(), 2, "a single one")
    t:close_windows()

    -- the reader is faster
    sleep_and_wake()
    t:broadcast("ExitScreensaver")
    t:hold(t:word_box("river"))
    t:wait(2.5)
    t:check(t:card() and not review(), "no review card over a word that is being looked up")
end
