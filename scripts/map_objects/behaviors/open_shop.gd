extends MapObjectBehavior
## A place that opens a Town building's shop on the map, the same window as in
## the Town: the War Machine Factory opens the Blacksmith's ("shop":
## "blacksmith"), whose war machines are bought for this run and ride along at
## once. The Trading Post opens the Marketplace ("market")
## at its own "effectiveness". The Weaponsmith opens the Blacksmith's with
## "copies" 2, under its own name: only a second of each war machine. It is never
## used up: each visit opens it again. The request carries the place's name as
## "title" (but the War Machine Factory's says Blacksmith), the rate as "rate"
## and the copies as "copies".

const SHOPS: Array[String] = ["blacksmith", "market"]
## The rate each shop needs.
const RATES := {"market": "effectiveness"}


static func problems(effect: Dictionary) -> PackedStringArray:
	var result := PackedStringArray()
	var shop := String(effect.get("shop", ""))
	if not shop in SHOPS:
		result.append(UIText.t("'shop' must be one of %s") % ", ".join(SHOPS))
	if RATES.has(shop) and float(effect.get(RATES[shop], 0.0)) <= 0.0:
		result.append(UIText.t("needs '%s' above 0") % RATES[shop])
	return result


# Asks for the shop's window, with its title, rate and copies where it has them.
func visit(site: MapSite) -> Dictionary:
	var effect: Dictionary = site.entry["effect"]
	var shop := String(effect["shop"])
	var request := {"show": shop}
	if shop != "blacksmith" or effect.has("copies"):
		request["title"] = String(site.entry["name"])
	if RATES.has(shop):
		request["rate"] = float(effect[RATES[shop]])
	if effect.has("copies"):
		request["copies"] = int(effect["copies"])
	return request
