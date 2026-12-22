"""Render the five recorded test flights on one sheet."""

import sys
from pathlib import Path

import matplotlib.pyplot as plt
import numpy as np
from matplotlib.ticker import MaxNLocator

d = Path(sys.argv[1])
fig, axes = plt.subplots(3, 2, figsize=(11, 10))
fig.subplots_adjust(
    top=0.83, bottom=0.105, hspace=0.75, wspace=0.31, left=0.095, right=0.955
)
navy = "#152f43"
teal = "#007e79"
orange = "#bf5726"
fig.text(
    0.07,
    0.945,
    "RC FLIGHT SIMULATOR     /     JSBSIM     •     120 HZ",
    color=teal,
    weight="bold",
)
fig.text(
    0.07,
    0.887,
    d.name.replace("_", " ").title() + "   /   Flight checks",
    fontsize=26,
    color=navy,
    weight="bold",
)
for ax, (case, x, y, title, xlabel, ylabel) in zip(
    axes.flat,
    [
        ("takeoff", "t", "h", "01   Takeoff", "Time (s)", "Height AGL (m)"),
        (
            "landing",
            "t",
            "h",
            "02   Approach and touchdown",
            "Time (s)",
            "Height AGL (m)",
        ),
        ("cruise", "t", "v", "03   Cruise speed", "Time (s)", "Airspeed (m/s)"),
        ("cruise", "t", "h", "03   Cruise altitude", "Time (s)", "Height AGL (m)"),
        (
            "loop",
            "north",
            "h",
            "04   Inside loop • side view",
            "North (m)",
            "Height AGL (m)",
        ),
        (
            "barrel_roll",
            "east",
            "h",
            "05   Barrel roll • end view",
            "Cross-track distance (m)",
            "Height AGL (m)",
        ),
    ],
):
    data = np.genfromtxt(d / "flights" / (case + ".csv"), names=True, delimiter=",")
    if case == "barrel_roll":
        data = data[data["t"] <= 4.9]
        angle = np.arctan2(data["east"][-1], data["north"][-1])
        data["east"] = data["east"] * np.cos(angle) - data["north"] * np.sin(angle)
    if case == "landing":
        data = data[data["t"] <= 8]
    ax.set_title(title, loc="left", color=navy, weight="bold", pad=10)
    ax.plot(data[x], data[y], lw=2.1, color=teal)
    ax.scatter(data[x][-1], data[y][-1], s=28, c=orange, zorder=3)
    ax.set(xlabel=xlabel, ylabel=ylabel)
    ax.spines[:].set_visible(False)
    ax.tick_params(colors=navy, length=0, pad=5, labelsize=9)
    ax.yaxis.set_major_locator(MaxNLocator(5))
    ax.ticklabel_format(useOffset=False)
    ax.grid(color="#e3eaeb")
    ax.set_axisbelow(True)
    if case == "cruise":
        ax.axvspan(8, 18, color=teal, alpha=0.07)
        ax.text(
            0.55, 0.84, "Controls fixed", color=teal, transform=ax.transAxes, fontsize=9
        )
    if case in ["loop", "barrel_roll"]:
        ax.set_aspect("equal", adjustable="datalim")
        ax.scatter(data[x][::60], data[y][::60], s=12, color=navy)
fig.text(
    0.07,
    0.035,
    "Simulated in still air. Dots on maneuver paths mark 0.5 s intervals. Orange marks the end of each displayed trace.",
    color=navy,
    fontsize=9,
)
fig.savefig(d / "Flight-checks.pdf")
