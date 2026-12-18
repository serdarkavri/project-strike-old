class_name AgentData
extends RefCounted
## Static identity for one selectable squad agent: callsign, role, briefing and accent colour.


var id: StringName
var callsign: String
var role: String
var specialty: String
var bio: String
var color: Color


func _init(p_id: StringName, p_callsign: String, p_role: String, p_specialty: String, p_bio: String, p_color: Color) -> void:
	id = p_id
	callsign = p_callsign
	role = p_role
	specialty = p_specialty
	bio = p_bio
	color = p_color
