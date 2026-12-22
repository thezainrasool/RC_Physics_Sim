import pytest
import designer as studio
from pathlib import Path


def example():
    doc = studio.library()["aeroscout_s2"]
    doc["plane"]["name"] = "studio_sample"
    return doc


def test_reference_results():
    for key in studio.REF:
        data = studio.handle("reference", studio.library()[key])["data"]
        assert data["maximum"] > data["perf"]["stall_mps"]
        assert data["ratio"] > 0
        assert len(data["coeff"]["wing_root_CL"]) == 3


def test_protected(tmp_path):
    doc = example()
    for name in ("aeroscout_s2", "studio_../bad", "rascal"):
        doc["plane"]["name"] = name
        with pytest.raises(ValueError):
            studio.validate(doc, tmp_path)


def test_grid_limit(tmp_path):
    doc = example()
    doc["plane"]["analysis"].update(spanwise=45, chordwise=22)
    with pytest.raises(ValueError, match="480"):
        studio.validate(doc, tmp_path)


def test_save_copy_preview(tmp_path, monkeypatch):
    doc = example()
    doc["plane"]["wing"]["span"] = 1.13
    monkeypatch.setattr(studio, "ROOT", tmp_path)
    saved = studio.handle("save", doc)
    restored = studio.read(tmp_path / "designs/studio_sample.json")
    assert restored == doc
    preview = studio.handle("preview", restored)
    assert preview["m"]["span"] == 1.13
    assert saved["m"]["fraction_mac"] == pytest.approx(0.25)
    assert "webgl2" in preview["html"]


def test_airfoil(tmp_path, monkeypatch):
    import aerosandbox as asb

    doc = example()
    monkeypatch.setattr(studio, "ROOT", tmp_path)
    doc["plane"]["wing"]["airfoil"] = "../../bad.dat"
    with pytest.raises(ValueError):
        studio.validate(doc, tmp_path)
    doc["plane"]["wing"]["airfoil"] = "wing.dat"
    doc["foils"]["wing"] = "Imported foil\n" + "\n".join(
        f"{x} {z}" for x, z in asb.Airfoil("naca0012").coordinates
    )
    assert "webgl2" in studio.handle("preview", doc)["html"]


def test_publish_rolls_back(tmp_path, monkeypatch):
    monkeypatch.setattr(studio, "ROOT", tmp_path)
    stage = tmp_path / "stage"
    a, b = tmp_path / "a", tmp_path / "b"
    for path in [a, b, stage / "a", stage / "b"]:
        path.mkdir(parents=True)
    (a / ".studio").touch()
    (a / "before").touch()
    with pytest.raises(ValueError):
        studio.publish(stage, [a, b])
    assert (a / "before").exists() and not (b / ".studio").exists()
