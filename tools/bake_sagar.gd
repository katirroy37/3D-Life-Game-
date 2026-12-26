extends SceneTree
## Offline baker for Sagar. No procedural texture/audio creation on the game thread.
const SIZE := 256
const RATE := 16000

func _initialize() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 7729
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.057
	noise.fractal_octaves = 4
	var waves := noise.get_seamless_image(SIZE, SIZE)
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	noise.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
	noise.frequency = 0.074
	noise.fractal_octaves = 1
	var cells := noise.get_seamless_image(SIZE, SIZE)
	var packed := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			var dx := waves.get_pixel((x+1)%SIZE, y).r - waves.get_pixel(posmod(x-1,SIZE), y).r
			var dz := waves.get_pixel(x, (y+1)%SIZE).r - waves.get_pixel(x, posmod(y-1,SIZE)).r
			var lace := 1.0 - smoothstep(0.01, 0.16, cells.get_pixel(x,y).r)
			packed.set_pixel(x,y,Color(0.5 + dx * 1.7, 0.5 + dz * 1.7, waves.get_pixel(x,y).r, lace))
	packed.generate_mipmaps()
	var err := ResourceSaver.save(ImageTexture.create_from_image(packed), "res://environment/ocean/surf_detail.res", ResourceSaver.FLAG_COMPRESS)
	if err != OK:
		quit(err)
		return

	# Seamless filtered surf bed. The in-game source follows the closest breaking wave.
	var rng := RandomNumberGenerator.new()
	rng.seed = 23517
	var wav := AudioStreamWAV.new()
	wav.mix_rate = RATE
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = RATE * 8
	var data := PackedByteArray()
	data.resize(wav.loop_end * 2)
	var low := 0.0
	var mid := 0.0
	var hiss := 0.0
	for i in wav.loop_end:
		var t := TAU * float(i) / wav.loop_end
		var white := rng.randf_range(-1.0,1.0)
		low = lerpf(low,white,0.047)
		mid = lerpf(mid,white,0.21)
		hiss = lerpf(hiss,white,0.61)
		var wash := 0.52 + 0.23 * sin(2*t) + 0.12 * sin(3*t) + 0.07 * cos(7*t)
		var sample := low * 1.6 + mid * 0.46 + (hiss-mid) * wash * 0.6
		data.encode_s16(i*2,clampi(roundi(sample * 23000),-32767,32767))
	wav.data = data
	quit(ResourceSaver.save(wav, "res://environment/ocean/breakers.res"))
