extends Control
var heading := 0.0
var calm := true

func _draw():
    var center=Vector2(91,91)
    draw_circle(center,86,Color("14171a"))
    draw_arc(center,78,0,TAU,80,Color("6b7078"),1.5,true)
    for i in range(36):
        var d=Vector2.UP.rotated(TAU*i/36.)
        draw_line(center+d*73,center+d*78,Color("a4a8ae"),1.5,true)
    draw_rect(Rect2(83,49,16,84),Color("3a3e44"))
    for k in range(6):
        draw_line(Vector2(91,55+k*13),Vector2(91,62+k*13),Color.WHITE,2)
    for i in range(4):
        var at=center+Vector2.UP.rotated(i*PI/2)*61
        draw_string(ThemeDB.fallback_font,at+Vector2(-9,5),["N","E","S","W"][i],HORIZONTAL_ALIGNMENT_CENTER,18,14,Color.WHITE)
    if not calm:
        var flow=Vector2.DOWN.rotated(heading)
        var right=flow.orthogonal()
        var tip=center+flow*44
        draw_line(center-flow*44,tip,Color("dfff53"),4,true)
        draw_colored_polygon(PackedVector2Array([tip+flow*4,tip-flow*12+right*10,tip-flow*12-right*10]),Color("dfff53"))
