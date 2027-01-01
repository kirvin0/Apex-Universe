extends RefCounted
## One tiny atlas shared by all paint schemes and plates. Each letter is five
## columns wide. Rasterize at load, independently of locale and UI scaling.
const TYPE:={
	"0":[14,17,19,21,25,17,14],"1":[4,12,4,4,4,4,14],"2":[14,17,1,2,4,8,31],
	"3":[30,1,1,14,1,1,30],"4":[2,6,10,18,31,2,2],"5":[31,16,16,30,1,1,30],
	"6":[14,16,16,30,17,17,14],"7":[31,1,2,4,8,8,8],"8":[14,17,17,14,17,17,14],
	"9":[14,17,17,15,1,1,14],"A":[14,17,17,31,17,17,17],"B":[30,17,17,30,17,17,30],
	"C":[15,16,16,16,16,16,15],"D":[30,17,17,17,17,17,30],"E":[31,16,16,30,16,16,31],
	"F":[31,16,16,30,16,16,16],"G":[15,16,16,23,17,17,15],"H":[17,17,17,31,17,17,17],
	"I":[31,4,4,4,4,4,31],"K":[17,18,20,24,20,18,17],"L":[16,16,16,16,16,16,31],
	"M":[17,27,21,21,17,17,17],"N":[17,25,25,21,19,19,17],"O":[14,17,17,17,17,17,14],
	"P":[30,17,17,30,16,16,16],"R":[30,17,17,30,20,18,17],"S":[15,16,16,14,1,1,30],
	"T":[31,4,4,4,4,4,4],"U":[17,17,17,17,17,17,14],"V":[17,17,17,17,17,10,4],
	"Y":[17,17,10,4,4,4,4]," ":[0,0,0,0,0,0,0]}
const COMPANIES:=[
	["NORTH","BLACKSTONE",Color("17495b"),Color("e5b553")],
	["TRANSIT","VALLEY  05",Color("283245"),Color("ed693d")],
	["TIMBER","FOREST",Color("285247"),Color("e2d5a5")],
	["PARCEL","VALLEY",Color("83412b"),Color("ffc671")]]
static func _text(img:Image,caption:String,x:int,y:int,size:int,ink:Color)->void:
	for letter in caption:
		var rows:Array=TYPE[letter]
		for row in 7:
			for col in 5:
				if rows[row]&(16>>col):
					img.fill_rect(Rect2i(x+col*size,y+row*size,size,size),ink)
		x+=size*6

static func texture()->ImageTexture:
	var img:=Image.create(256,320,false,Image.FORMAT_RGBA8)
	img.fill(Color("e5e3d8"))
	for i in 4:
		var c:Array=COMPANIES[i]
		var y:=64*i
		img.fill_rect(Rect2i(0,y,256,64),c[2])
		img.fill_rect(Rect2i(0,y+60,256,4),c[3])
		for j in 42:
			var x:=int(12+abs(21-j)*(1. if i%2 else -.54))
			for offset in [0,16]:img.fill_rect(Rect2i(10+offset+x,y+9+j,11,1),c[3])
		_text(img,c[0],76,y+8,4,Color("fafaf5"))
		_text(img,c[1],76,y+41,2,c[3])
	for i in 12:_text(img,"0123456789BV"[i],i*16+3,261,2,Color("101921"))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
