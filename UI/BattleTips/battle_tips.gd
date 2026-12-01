extends VBoxContainer

const TIPS := [
	(
		"The first number on the creatures are their [mark]Attack[/mark], the second number is their "
		+ "[mark]HP.[/mark] Their abilities will affect those numbers."
	),
	(
		"You gain [mark]RiP points by killing[/mark] enemy creatures. "
		+ "You'll keep your unused RiP points for the next rounds."
	),
	(
		"Rearrange the positions of your army before the first round of the fight. "
		+ "Once the battle starts, your cards movement will be determined by their abilities."
	),
	"Your run will last until you have an army or RiP points. Manage your side accordingly.",
	"You can revive every creature from the Graveyard. However they get weaker by each revival.",
	(
		"The green dot next to the creatures shows how many times they were resurrected. "
		+ "Those are called [mark]MARK[/mark]s."
	),
	(
		"The Graveyard has 9 slots. If too many creatures are there "
		+ "the ones that died first will disappear."
	),
	(
		"If you revive a creature too many times, it'll become a 1/1 "
		+ "[mark]Poop Warrior[/mark] for the rest of the run."
	),
	"Thanks for playing our game, have fun!",
]

var _run: DeckRun

@onready var _panel: PanelContainer = $Panel
@onready var _copy: RichTextLabel = $Panel/Content/Copy
@onready var _previous: Button = $Panel/Content/Navigation/Previous
@onready var _counter: Label = $Panel/Content/Navigation/Counter
@onready var _next: Button = $Panel/Content/Navigation/Next
@onready var _toggle: Button = $Toggle


func display(run: DeckRun) -> void:
	_run = run
	_refresh()


func _refresh() -> void:
	var index := _run.battle_tip_index
	var mark_tag := "[color=#%s]" % Card2D.MARK_COLOR.to_html(false)
	_copy.text = TIPS[index].replace("[mark]", mark_tag).replace("[/mark]", "[/color]")
	_counter.text = "%d/%d" % [index + 1, TIPS.size()]
	_previous.disabled = index == 0
	_next.disabled = index == TIPS.size() - 1
	_panel.visible = _run.battle_tips_open
	_toggle.text = "Hide Tips" if _run.battle_tips_open else "Show Tips"


func _turn_page(step: int) -> void:
	_run.battle_tip_index = clampi(_run.battle_tip_index + step, 0, TIPS.size() - 1)
	_refresh()


func _on_toggle_pressed() -> void:
	_run.battle_tips_open = not _run.battle_tips_open
	_refresh()
