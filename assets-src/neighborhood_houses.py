"""Residential vocabulary: dimensions and palettes, independent of Blender."""
STYLES={
 'queen_anne':{'size':(10,12,7.0),'colors':[(111,138,132),(161,113,125)],'features':'Corner octagonal turret, wraparound porch, fish-scale front gable, turned columns'},
 'foursquare':{'size':(10,10,6.6),'colors':[(153,151,111),(113,134,151)],'features':'Two-storey box, hipped roof, front dormer and full-width porch'},
 'tudor_cottage':{'size':(10,9,3.5),'colors':[(215,202,168),(180,174,156)],'features':'Steep intersecting gables, dark half timber, arched plank door'},
 'colonial':{'size':(12,10,6.6),'colors':[(201,199,175),(163,180,174)],'features':'Symmetrical five-bay facade, brick first floor, side-gabled roof and side porch'},
 'cape_cod':{'size':(10,8,3.3),'colors':[(173,184,177),(182,169,142)],'features':'Compact side-gabled one-and-a-half storey house, twin dormers'},
 'split_level':{'size':(16,10,3.4),'colors':[(155,154,123),(173,153,127)],'features':'Offset floor heights, broad low roof, brick lower storey and picture window'},
 'mill_cottage':{'size':(8,8,3.3),'colors':[(209,199,158),(147,166,151)],'features':'Modest hip-roof single-storey mill cottage with deep full porch'},
 'mill_duplex':{'size':(12,8,3.3),'colors':[(167,182,183),(198,172,142)],'features':'Hip-roof mill duplex with paired independent entrances and stairs'},
}
NAMES=['house_'+s+a for s in STYLES for a in ('','_alt')]
