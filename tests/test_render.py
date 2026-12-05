from supvan_e11_mcp import protocol as P
from supvan_e11_mcp import render


def ink_columns(img):
    px = img.load()
    return {x for x in range(img.width) for y in range(img.height) if px[x, y] == 0}


def test_cut_line_marks_the_printed_end_of_a_short_label():
    plain = render.render(render.LabelSpec(text="P-0101\nM.2 screws", length_mm=35, qr="https://example.org/i/1"))
    cut = render.render(
        render.LabelSpec(text="P-0101\nM.2 screws", length_mm=35, qr="https://example.org/i/1", cut_line=True)
    )
    assert plain.width == cut.width == 35 * P.DOTS_PER_MM
    line = cut.width - P.MARGIN_DOTS - 2
    assert {line, line + 1} <= ink_columns(cut)
    assert line not in ink_columns(plain)
    # the printer skips its margin columns, so nothing may sit in them
    assert cut.width - 1 not in ink_columns(cut)
    # dashed, not solid: some of the column is blank
    px = cut.load()
    assert 0 < sum(px[line, y] == 0 for y in range(cut.height)) < cut.height
