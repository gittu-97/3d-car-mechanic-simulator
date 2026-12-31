class_name Ads
extends RefCounted
## The made-up brands that advertise in the city. tests/bake/ad_painter.gd sets them as pictures once ("signs" in
## tests/bake/bake.gd); the game only needs their colours and which picture has which shape.
##
## assets/signs/ads_art.res holds pictures without letters, ads_ink.res their letters as distances to the edge, so that
## they stay sharp from close by: red = headline, green = name, tagline and small print, blue = boxes and badges.

enum Format { TALL, WIDE, BANNER, WALL_TALL, WALL_WIDE }

const ASPECT: Array[float] = [2.0 / 3.0, 16.0 / 9.0, 4.0, 2.0 / 3.0, 16.0 / 9.0]  ## width / height
const ART := "res://assets/signs/ads_art.res"
const INK := "res://assets/signs/ads_ink.res"
const NAMES_SHEET := "res://assets/signs/names.res"  ## two columns of cells of 1024 x 128; metadata "sizes" = pixels of each name
const NEON_SHEET := "res://assets/signs/neon.res"  ## four columns of cells of 512 x 256
const NAME_CELL := Vector2i(1024, 128)
const NEON_CELL := Vector2i(512, 256)

## Letters that stand out from a wall or a roof: the shops of City, then the large ones.
const NAMES := ["PIZZA", "DELI & GROCERY", "BAGELS", "LAUNDROMAT", "NAIL SALON", "WINE & LIQUOR", "PHARMACY", "COFFEE", "HARDWARE", "BARBER SHOP", "FLOWERS", "DINER",
		"BOOKS", "RAMEN BAR", "TAILOR", "PAWN SHOP", "99 CENT STORE", "ELECTRONICS", "SHOE REPAIR", "JAZZ CLUB", "NOODLES", "BAKERY", "RECORDS", "OPTICIAN", "FRESH FISH", "DUMPLINGS", "LOCKSMITH", "GYM",
		"GRAND HOTEL", "HARBOR BANK", "ATLAS STORAGE", "BROADWAY MOTORS", "AUTO PARTS"]
const ROOF_NAMES: Array[int] = [28, 29, 30]
const NEON := ["PIZZA", "WINE & LIQUOR", "COFFEE", "BARBER SHOP", "DINER", "RAMEN BAR", "JAZZ CLUB", "NOODLES", "RECORDS", "BAGELS", "DUMPLINGS", "PHARMACY", "NAIL SALON", "PAWN SHOP", "GYM", "FLOWERS"]

## Ground from above to below, highlight of the picture, box, headline, small letters.
const BRANDS := [
	{id = &"cola", name = "Big City Cola", head = "TASTE\nTHE CITY", tag = "Real sugar. Real bubbles. Since 1931.", small = "Please recycle this bottle. Big City Cola Bottling Co.", badge = "ICE\nCOLD",
		top = Color(0.72, 0.02, 0.05), low = Color(0.4, 0.0, 0.03), accent = Color(1.0, 0.72, 0.25), box = Color(1.0, 0.94, 0.84), ink = Color(1.0, 0.96, 0.9), fine = Color(1.0, 0.88, 0.7)},
	{id = &"train", name = "Palace Theatre", head = "NIGHT\nTRAIN", tag = "THE MUSICAL", small = "Tuesday to Sunday 8 PM. Tickets at the box office on 5th Avenue.", badge = "FINAL\nWEEKS",
		top = Color(0.03, 0.05, 0.2), low = Color(0.2, 0.05, 0.32), accent = Color(1.0, 0.78, 0.35), box = Color(0.85, 0.62, 0.2), ink = Color(1.0, 0.86, 0.52), fine = Color(0.93, 0.9, 1.0)},
	{id = &"bank", name = "Harbor Bank", head = "SAVE FOR\nTHE VIEW", tag = "Accounts that grow with your plans.", small = "Annual rate for new savings accounts. Terms and conditions apply.", badge = "4.2%\nA YEAR",
		top = Color(0.05, 0.3, 0.5), low = Color(0.02, 0.12, 0.28), accent = Color(1.0, 0.66, 0.35), box = Color(0.98, 0.72, 0.28), ink = Color(1.0, 1.0, 1.0), fine = Color(0.8, 0.93, 1.0)},
	{id = &"radio", name = "Skyline FM 98", head = "TURN\nIT UP", tag = "The city's morning show, 6 to 10.", small = "Also on your phone. skyline98.example", badge = "98.0\nFM",
		top = Color(0.14, 0.02, 0.32), low = Color(0.75, 0.08, 0.42), accent = Color(1.0, 0.45, 0.3), box = Color(0.1, 0.95, 0.85), ink = Color(1.0, 0.98, 0.92), fine = Color(1.0, 0.85, 0.92)},
	{id = &"hotel", name = "The Grand Hotel", head = "STAY\nGRAND", tag = "Four hundred rooms above Park Avenue.", small = "Reservations day and night at the front desk.", badge = "EST.\n1908",
		top = Color(0.03, 0.12, 0.13), low = Color(0.02, 0.05, 0.07), accent = Color(0.88, 0.7, 0.38), box = Color(0.8, 0.62, 0.32), ink = Color(0.98, 0.91, 0.75), fine = Color(0.88, 0.8, 0.62)},
	{id = &"burger", name = "Turbo Burger", head = "DOUBLE\nTURBO", tag = "Two patties. Three cheeses. No brakes.", small = "At participating restaurants for a limited time. Serving suggestion.", badge = "ONLY\n$4.99",
		top = Color(1.0, 0.68, 0.06), low = Color(0.93, 0.3, 0.02), accent = Color(1.0, 0.93, 0.6), box = Color(0.72, 0.03, 0.03), ink = Color(1.0, 1.0, 0.97), fine = Color(0.24, 0.05, 0.02)},
	{id = &"shoes", name = "ZEBRA", head = "RUN\nWILD", tag = "The new Savanna 2. Light as a stripe.", small = "Zebra Sneakers, Broadway and 14th Street.", badge = "NEW",
		top = Color(0.93, 0.92, 0.89), low = Color(0.72, 0.72, 0.7), accent = Color(1.0, 0.27, 0.06), box = Color(1.0, 0.27, 0.06), ink = Color(0.03, 0.03, 0.035), fine = Color(0.08, 0.08, 0.09)},
	{id = &"phone", name = "aurora", head = "SEE MORE\nNIGHT", tag = "Aurora Nine. The camera that never sleeps.", small = "Picture on the screen simulated. Service sold separately.", badge = "FROM\n$29",
		top = Color(0.01, 0.04, 0.09), low = Color(0.02, 0.14, 0.18), accent = Color(0.2, 1.0, 0.7), box = Color(0.12, 0.8, 0.6), ink = Color(0.94, 1.0, 0.98), fine = Color(0.66, 0.9, 0.86)},
	{id = &"island", name = "Island Ferry", head = "SUMMER\nIS CLOSE", tag = "Forty minutes from Pier 9 to the beach.", small = "Every half hour from May to September. Bicycles ride free.", badge = "KIDS\nFREE",
		top = Color(0.1, 0.55, 0.75), low = Color(1.0, 0.62, 0.32), accent = Color(1.0, 0.9, 0.5), box = Color(0.95, 0.25, 0.2), ink = Color(0.03, 0.14, 0.32), fine = Color(0.05, 0.12, 0.25)},
	{id = &"velvet", name = "Velvet", head = "BOLD\nALL NIGHT", tag = "Twelve reds that stay until breakfast.", small = "Velvet Cosmetics, New York. Not tested on animals.", badge = "12\nREDS",
		top = Color(0.45, 0.01, 0.14), low = Color(0.14, 0.0, 0.05), accent = Color(1.0, 0.36, 0.45), box = Color(0.93, 0.7, 0.55), ink = Color(1.0, 0.9, 0.87), fine = Color(0.97, 0.76, 0.72)},
	{id = &"whiskey", name = "Oak & Son", head = "TAKE\nYOUR TIME", tag = "Straight whiskey, eight years in the barrel.", small = "Please drink responsibly. 43% alcohol by volume.", badge = "8\nYEARS",
		top = Color(0.17, 0.07, 0.025), low = Color(0.05, 0.02, 0.01), accent = Color(0.95, 0.55, 0.14), box = Color(0.82, 0.58, 0.25), ink = Color(0.97, 0.87, 0.66), fine = Color(0.88, 0.72, 0.48)},
	{id = &"airline", name = "Cloud Nine Airlines", head = "ABOVE\nIT ALL", tag = "Coast to coast, four times a day.", small = "One way, taxes included. Seats are limited.", badge = "FROM\n$89",
		top = Color(0.04, 0.24, 0.66), low = Color(0.13, 0.43, 0.82), accent = Color(1.0, 1.0, 1.0), box = Color(1.0, 0.8, 0.1), ink = Color(1.0, 1.0, 1.0), fine = Color(1.0, 1.0, 1.0)},
]
const BANNERS: Array[int] = [0, 5, 2, 11, 6]  ## brands that also have a long, low board

## Painted on brick by hand: few colours, big letters.
const WALLS := [
	{id = &"coffee", name = "Gotham", head = "COFFEE", tag = "ROASTED ON BROADWAY", small = "SINCE 1924", shape = Format.WALL_TALL,
		top = Color(0.1, 0.17, 0.13), low = Color(0.1, 0.17, 0.13), accent = Color(0.9, 0.82, 0.62), box = Color(0.62, 0.15, 0.09), ink = Color(0.93, 0.86, 0.68), fine = Color(0.93, 0.86, 0.68)},
	{id = &"soap", name = "Liberty", head = "SOAP", tag = "FLOATS. FOAMS. FORGIVES.", small = "FIVE CENTS A BAR", shape = Format.WALL_TALL,
		top = Color(0.09, 0.2, 0.36), low = Color(0.09, 0.2, 0.36), accent = Color(0.92, 0.88, 0.76), box = Color(0.75, 0.55, 0.16), ink = Color(0.95, 0.91, 0.8), fine = Color(0.95, 0.9, 0.76)},
	{id = &"paint", name = "Keystone", head = "PAINT CO", tag = "COVERS EVERY WALL IN TOWN", small = "THIS ONE TOO", shape = Format.WALL_TALL,
		top = Color(0.84, 0.75, 0.55), low = Color(0.84, 0.75, 0.55), accent = Color(0.62, 0.12, 0.08), box = Color(0.12, 0.2, 0.3), ink = Color(0.6, 0.1, 0.07), fine = Color(0.12, 0.18, 0.26)},
	{id = &"moving", name = "Atlas", head = "MOVING & STORAGE", tag = "WE CARRY THE CITY", small = "FIREPROOF WAREHOUSE - FREE ESTIMATES", shape = Format.WALL_WIDE,
		top = Color(0.76, 0.58, 0.2), low = Color(0.76, 0.58, 0.2), accent = Color(0.1, 0.11, 0.13), box = Color(0.55, 0.1, 0.07), ink = Color(0.09, 0.1, 0.12), fine = Color(0.09, 0.1, 0.12)},
	{id = &"flour", name = "Empire", head = "FLOUR MILLS", tag = "THE BREAD OF THE FIVE BOROUGHS", small = "SIFTED TWICE - SOLD EVERYWHERE", shape = Format.WALL_WIDE,
		top = Color(0.86, 0.8, 0.66), low = Color(0.86, 0.8, 0.66), accent = Color(0.7, 0.45, 0.12), box = Color(0.1, 0.24, 0.17), ink = Color(0.1, 0.24, 0.17), fine = Color(0.35, 0.12, 0.07)},
	{id = &"piano", name = "Delancey", head = "PIANOS", tag = "TUNED - RENTED - HOISTED", small = "SHOWROOM ON 14TH STREET", shape = Format.WALL_WIDE,
		top = Color(0.12, 0.09, 0.09), low = Color(0.12, 0.09, 0.09), accent = Color(0.9, 0.85, 0.72), box = Color(0.58, 0.42, 0.14), ink = Color(0.92, 0.86, 0.7), fine = Color(0.88, 0.74, 0.42)},
]


## All pictures in the order of the layers of the two textures: [brand, format].
static func layers() -> Array[Array]:
	var all: Array[Array] = []
	for format: Format in [Format.TALL, Format.WIDE]:
		for brand: Dictionary in BRANDS:
			all.append([brand, format])
	for i in BANNERS:
		all.append([BRANDS[i], Format.BANNER])
	for brand: Dictionary in WALLS:
		all.append([brand, brand.shape])
	return all


## First layer and number of pictures of this shape.
static func pages(format: Format) -> Vector2i:
	match format:
		Format.TALL:
			return Vector2i(0, BRANDS.size())
		Format.WIDE:
			return Vector2i(BRANDS.size(), BRANDS.size())
		Format.BANNER:
			return Vector2i(BRANDS.size() * 2, BANNERS.size())
	var first := BRANDS.size() * 2 + BANNERS.size()
	var shapes := WALLS.map(func(brand: Dictionary) -> int: return brand.shape)
	return Vector2i(first + shapes.find(format), shapes.count(format))


## Largest picture of this shape that fits into the space.
static func fit(format: Format, space: Vector2) -> Vector2:
	var width := minf(space.x, space.y * ASPECT[format])
	return Vector2(width, width / ASPECT[format])


## Letters on a box or badge: whichever colour of the brand stands out most.
static func on_box(brand: Dictionary) -> Color:
	var box: float = (brand.box as Color).get_luminance()
	var best := Color(1.0, 0.98, 0.94)
	for key: StringName in [&"ink", &"top", &"low", &"fine"]:
		if absf((brand[key] as Color).get_luminance() - box) > absf(best.get_luminance() - box):
			best = brand[key]
	return best


## Colour of the light that a picture throws on the street.
static func glow(layer: int) -> Color:
	var brand: Dictionary = layers()[layer][0]
	return (brand.top as Color).lerp(brand.low, 0.5).lerp(brand.accent, 0.3)


## How well a painting stands out from bricks of this brightness.
static func contrast(layer: int, brick: float) -> float:
	return absf((layers()[layer][0].top as Color).get_luminance() - brick)
