extends RefCounted
# One capacity and palette for local seats, lobby cards, bots and network rooms.
const MAX_PLAYERS := 12
const COLORS := [Color("e8c547"),Color("5fc9b8"),Color("f08a6c"),Color("b59cf0"),Color("7cb5ee"),Color("f4a8cb"),Color("b8d76a"),Color("f2ac45"),Color("8a9cfa"),Color("ec6f9e"),Color("63d8e6"),Color("d5bea3")]
static func local_id(id: String) -> bool:
 if id=="1":return true
 return id.begins_with("local") and id.trim_prefix("local").is_valid_int() and id=="local%d" % int(id.trim_prefix("local")) and int(id.trim_prefix("local")) in range(2,MAX_PLAYERS+1)
static func profile_id(id: String) -> bool:
 return local_id(id) or (id.begins_with("bot") and id.trim_prefix("bot").is_valid_int() and id=="bot%d" % int(id.trim_prefix("bot")) and int(id.trim_prefix("bot")) in range(1,MAX_PLAYERS+1))
