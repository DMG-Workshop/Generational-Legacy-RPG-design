## The world clock: real time, for a world that runs while the player moves in it, turned into the same spans
## of years that actions pass. Hunting, resting and training pass whole years through GameDynasty.pass_time;
## a sandbox feeds this clock the seconds that go by instead, and it hands the world one `clock_span_years`
## at a time through the very same call, so ageing, wages, disease, weather, the death roll and the Ages work
## alike under either. Time not yet a whole span is carried (and saved) until the next feed. The clock holds
## still while a fight is on, an event waits for an answer, or the heir has died and the line is choosing.
## Logic only: the caller decides what "a second" is. Tunables: balance.json "clock_*".
class_name GameClock
extends RefCounted


## The most spans one feed passes (a feed is a frame's seconds; more than this is a mistake, not a long wait).
const MAX_SPANS := 1000


## Whether the world may move on right now.
static func running(d: GameDynasty) -> bool:
	return d.state == "life" and d.battle == null and d.pending_event.is_empty()


## Seconds of play it takes a year to pass.
static func seconds_per_year() -> float:
	return maxf(0.001, float(GameData.bal("clock_seconds_per_year")))


## The least time the world lives through at once, in years (what an action's year already is).
static func span_years() -> float:
	return maxf(0.01, float(GameData.bal("clock_span_years")))


## `seconds` of real time go by. Returns the messages of whatever the world lived through. Held time is lost,
## not saved up: a fight does not bank years. With `day` false only the years move, not the hour (GameDay): a tile walked by hand,
## whose day goes by in real time (GameSandbox.feed_clock).
static func feed(d: GameDynasty, seconds: float, msgs: Array = [], day: bool = true) -> Array:
	if is_nan(seconds) or is_inf(seconds) or seconds <= 0.0 or not running(d):   # NaN and infinite time never reach the world
		return msgs
	if not is_finite(d.clock_carry) or d.clock_carry < 0.0:
		d.clock_carry = 0.0
	if day:
		d.world_seconds += seconds   # the day follows these (GameDay); they stop with the clock
	d.clock_carry += seconds / seconds_per_year()
	var span := span_years()
	var spans := 0
	while d.clock_carry >= span and running(d) and spans < MAX_SPANS:
		d.clock_carry -= span
		d.pass_time(span, msgs)
		spans += 1
	if d.clock_carry >= span:   # the world stopped (a fight, an event, a death) or one feed was absurdly long: what is left over is lost, not banked
		d.clock_carry = fmod(d.clock_carry, span)
	return msgs


## `seconds` of the day go by and no years: the day and night (GameDay) keep their real-time pace while the heir walks by hand, whose
## years each tile pays by distance (GameSandbox.feed_clock), and a walk ordered from the map moves the hour on by its days
## (GameWalkTrip). Only while the clock runs, as `feed`.
static func feed_day(d: GameDynasty, seconds: float) -> void:
	if is_finite(seconds) and seconds > 0.0 and running(d):
		d.world_seconds += seconds


## Years the clock holds, not yet lived through.
static func carried(d: GameDynasty) -> float:
	return d.clock_carry
