class_name OfflineVoiceBridge
extends Node

signal speech_recognized(text: String, detected_lang: String)
signal npc_replied(npc_name: String, reply_text: String, action_code: String)

var is_listening: bool = false
var current_language: String = "ar-DZ"

func start_listening(lang_code: String = "ar-DZ") -> void:
	current_language = lang_code
	if OS.get_name() == "Android":
		OS.request_permission("android.permission.RECORD_AUDIO")
	is_listening = true

func stop_listening_and_process(fallback_text: String = "") -> void:
	is_listening = false
	var spoken: String = fallback_text.strip_edges()
	if spoken.is_empty():
		spoken = "وين راهي أقرب محطة بنزين؟"
	speech_recognized.emit(spoken, current_language)

func evaluate_npc_command(npc_name: String, player_text: String) -> Dictionary:
	var lower: String = player_text.to_lower()
	var reply: String = "مرحبا بيك خويا ديدين! واش تحتاج؟"
	var action: String = "IDLE"

	if "بنزين" in lower or "وقود" in lower or "essence" in lower or "fuel" in lower:
		reply = "أقرب محطة وقود نفطال راهي على بعد 400 متر قدامك، راني علمتهالك في الخريطة."
		action = "MARK_FUEL"
	elif "مقهى" in lower or "قهوة" in lower or "café" in lower or "cafe" in lower:
		reply = "كاين قهوة هايلة في الدخلة الجاية على اليمين، تفضل بصحتك ديدين."
		action = "MARK_CAFE"
	elif "سباق" in lower or "course" in lower or "race" in lower:
		reply = "واجـد للسباق يا كانون 16! خلينا نشوفو شكون يربح."
		action = "START_RACE"
	elif "اتبعني" in lower or "ارواح" in lower or "suis" in lower or "follow" in lower:
		reply = "راني معاك وين ما تروح يا خويا ديدين!"
		action = "FOLLOW_DIDINE"

	if DisplayServer.tts_get_voices().size() > 0:
		DisplayServer.tts_speak(reply, DisplayServer.tts_get_voices()[0]["id"])

	npc_replied.emit(npc_name, reply, action)
	return {"reply": reply, "action": action}
