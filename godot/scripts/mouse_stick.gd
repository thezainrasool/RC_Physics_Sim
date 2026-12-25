extends Node2D
var stick := Vector2.ZERO

func _draw():
    var end := stick*110.0
    draw_circle(Vector2.ZERO,110,Color("10111342"))
    draw_arc(Vector2.ZERO,110,0,TAU,72,Color("ffffffcc"),1.7,true)
    draw_line(Vector2(-9,0),Vector2(9,0),Color.WHITE,2)
    draw_line(Vector2(0,-9),Vector2(0,9),Color.WHITE,2)
    draw_line(Vector2.ZERO,end,Color("dfff53"),3,true)
    draw_circle(end,10,Color("14160a"))
    draw_circle(end,7,Color("dfff53"))
