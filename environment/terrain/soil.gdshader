shader_type spatial;
render_mode cull_back;
// Linear data textures. R is broad variation, G is broken ground, B is fine grass,
// A is grit. UV.x carries the distance to the original road, in metres.
uniform sampler2D detail : repeat_enable, filter_linear_mipmap;
uniform sampler2D paths : repeat_disable, filter_linear_mipmap;
varying vec3 world;
varying vec3 slope_normal;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	slope_normal = NORMAL;
}
void fragment() {
	vec2 p=world.xz;
	float y=world.y;
	float dist=length(CAMERA_POSITION_WORLD-world);
	vec4 land=texture(detail,p/467.0);
	vec4 patch=texture(detail,(p+land.rg*4.)/77.);
	vec4 tuft=texture(detail,p/9.3);
	vec4 grain=texture(detail,p/2.77);
	float fleck=tuft.b-.5;
	float broken=patch.g-.5;
	float grit=grain.a-.5;
	float soft=land.r*.72+patch.r*.28;
	float dry=smoothstep(.36,.75,soft+.18*broken+.14*(tuft.r-.5)+.05*fleck);
	float bare=smoothstep(.57,.79,.52*land.g+.48*patch.g+.23*(tuft.g-.5)+.08*grit);
	float bank=abs(p.y+186.-7.*sin(p.x*.014)-3.*sin(p.x*.031));
	float wetness=1.-smoothstep(24.,61.,bank+broken*8.);
	vec3 green=mix(vec3(.139,.219,.114),vec3(.293,.39,.181),smoothstep(.22,.75,land.g*.4+patch.r*.6));
	vec3 straw=mix(vec3(.311,.311,.166),vec3(.451,.384,.222),smoothstep(.29,.69,patch.g));
	vec3 soil=mix(vec3(.239,.163,.107),vec3(.43,.318,.201),tuft.r);
	vec3 turf=mix(green,straw,dry*(1.-wetness*.69));
	turf*=1.+.59*fleck+.31*(tuft.g-.5)+.21*grit;
	vec3 field=mix(turf,soil*(1.+.52*grit),bare*.79);

	// Deeper deposit in the floodplain and narrow gravel margins along roads.
	float verge=1.-smoothstep(3.1,5.65,UV.x+broken*2.+fleck*.41);
	float gravel=tuft.a*.6+grain.a*.4;
	vec3 dust=mix(vec3(.308,.225,.153),vec3(.508,.42,.307),gravel);
	field=mix(field,dust*(1.+.48*grit+.23*broken),verge*.9);

	// A winding double-track network follows the ground mesh itself.
	vec2 mask_uv=(p-vec2(-192.,-384.))/vec2(384.,480.);
	vec2 track=texture(paths,mask_uv).rg;
	float d=track.x*4.+.12*(tuft.g-.5)+.05*grit;
	float width=1.36+.42*broken+.15*fleck;
	float path=(1.-smoothstep(width-.34,width+.25,d))*(1.-smoothstep(200.,440.,dist));
	float rut=1.-smoothstep(.062,.205+min(fwidth(d),.6),abs(d-.61));
	float tread=smoothstep(.48,.88,track.g)*(1.-smoothstep(9.,22.,dist));
	vec3 clay=mix(vec3(.392,.283,.182),vec3(.536,.414,.277),tuft.g);
	clay*=1.+.38*grit+.21*broken-rut*(.21+.16*tread);
	float median=(1.-smoothstep(.05,.5,d)) * smoothstep(.32,.7,patch.g+.19*fleck);
	field=mix(field,mix(clay,turf,.74*median),path);

	// Rock follows actual face angles. Inclined bands create sedimentary strata.
	vec3 n=normalize(slope_normal);
	vec3 face=normalize(cross(dFdx(world),dFdy(world)));
	if (face.y<0.) face=-face;
	float steep=1.-max(0.,mix(n.y,face.y,.32));
	float hill=smoothstep(4.,21.,y);
	float rocky=smoothstep(.058,.31,steep+hill*(.072+.18*broken)+.057*(tuft.r-.5)+.025*fleck);
	vec4 layers=texture(detail,vec2(p.x*.044+p.y*.029,y*.14+p.x*.008+p.y*.013+patch.r*.07));
	float strata=smoothstep(.31,.66,layers.r+.2*(layers.g-.5));
	vec3 stone=mix(vec3(.221,.205,.188),vec3(.396,.36,.309),strata);
	stone*=1.+.26*broken+.22*(layers.g-.5)+.15*grit;
	field=mix(field,stone,rocky*(1.-path*.86));
	// Sand bars dissolve into soil. The lowest band follows the actual waterline.
	float shore=1.-smoothstep(27.7,33.2,bank+broken*6.+(tuft.r-.5)*2.1+grit*.41);
	shore*=1.-smoothstep(.98,2.75,y);
	float wet=1.-smoothstep(.085,.49,y+fleck*.1+.15*broken);
	vec3 beach=mix(vec3(.54,.457,.34),vec3(.233,.185,.135),wet);
	beach*=1.+.3*(tuft.g-.5)+.33*grit+.16*broken;
	field=mix(field,beach,shore);
	float plane=smoothstep(.58,.96,n.y);
	vec3 map_color=field*(.89+.19*land.r+.078*broken);
	ALBEDO=map_color;
	ROUGHNESS=.96-.44*wet*shore;
	SPECULAR=.11+.31*wet*shore;
	NORMAL=normalize(mat3(VIEW_MATRIX)*normalize(mix(n,face,(.22+.56*rocky)*(1.-.56*plane))));
}

