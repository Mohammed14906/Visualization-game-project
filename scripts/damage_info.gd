## What one hit carries. Built by the attacker, read by the victim.
class_name DamageInfo
extends RefCounted

var amount: float = 0.0
var poise_damage: float = 0.0
var knockback: float = 0.0
var source: Node3D = null
var attack_id: StringName = &""

static func make(attack: AttackDef, source: Node3D) -> DamageInfo:
	var d := DamageInfo.new()
	d.amount = attack.damage
	d.poise_damage = attack.poise_damage
	d.knockback = attack.knockback
	d.source = source
	d.attack_id = attack.id
	return d
