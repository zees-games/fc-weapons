"""Seats iron sights on a baked gun model and writes the `sight_rear` / `sight_front` marks the view runtime aims through.
Run: python3 tools/add_sights.py <addons/fc_weapons/assets/models> [name ...]   (plain Python, no Blender: the model's own meshes,
materials and textures pass through byte for byte; only the sight nodes are rebuilt).

Every run first strips the nodes an earlier pass added (`rear_*`, `front_*`, `sight_*`, plus the loose `feed_cover` / `bipod_*`
bars), then builds the parts in SPECS. A spec names a horizontal sight line height `line` (the runtime puts the eye on the rear
mark and does not tilt the gun, so both marks sit at that height) and parts that either reuse the model's own sight (no part) or
add a small piece seated ON the surface below it (the model or an earlier part): each part's bottom must be at or under the model top across its footprint, or
the run fails (a floating part is a defect). `rear_ring*` and `rear_base*` parts are drawn at the hip and aimed alike.
Stations are metres in the baked frame (origin at the grip, muzzle toward -Z, Y up). After a change, set each weapon's aim
in `AwWeaponArt.WEAPONS` to `(0, -line, z)`; the selftest measures it against the rear mark.
A `front_bead*` part is brass, the rest dark sight metal."""
import json, math, os, struct, sys

STRIP = ('rear_', 'front_', 'sight_', 'muzzle_bore', 'feed_cover', 'bipod_')
# A model whose far end is not its bore gets a `muzzle_bore` empty here: AwModelCache.muzzle_bore reads it. The quad's tube cluster centre is its bore; the plasma rifle's far end is the spike under its barrel port.
BORE = {'quad_rocket_launcher': (0.0, 0.175, -0.448), 'plasma_rifle': (0.0, 0.187, -0.575)}


def box(x0, x1, y0, y1, z0, z1):
    return ('frustum', (x0, x1, z0, z1, y0), (x0, x1, z0, z1, y1))


def taper(bottom, top):
    """bottom/top: (x0, x1, z0, z1, y). A front post keeps top z1 == bottom z1 so its eye-side face is vertical and reads dark."""
    return ('frustum', bottom, top)


def ring(cy, cz, ro, ri, depth):
    return ('ring', cy, cz, ro, ri, depth)


def notch(cz, y0, line, half_gap, half_w, depth):
    """Two shoulders either side of a gap, tops on the sight line (the front tip shows in the gap, level with them)."""
    return [('rear_notch-1', box(-half_w, -half_gap, y0, line, cz - depth / 2, cz + depth / 2)),
            ('rear_notch1', box(half_gap, half_w, y0, line, cz - depth / 2, cz + depth / 2))]


def beside(x, parts):
    """The same parts, moved [param x] off the centre plane: a model whose SIGHT_X is not 0 takes its built parts there too."""
    return [(name, ('beside', x, shape)) for name, shape in parts]


def rail_irons(rail, rz, fz, sink=0.003):
    """A ghost ring and an eared post on a flat top rail at y `rail`, for models with no iron sights. Line = rail + 0.032."""
    line = rail + 0.032
    return (line, rz, fz, [
        ('rear_base', taper((-0.0082, 0.0082, rz - 0.015, rz + 0.012, rail - sink), (-0.0055, 0.0055, rz - 0.004, rz + 0.004, line - 0.0100))),
        ('rear_ring', ring(line, rz, 0.0115, 0.0060, 0.004)),
        ('front_base', taper((-0.0082, 0.0082, fz - 0.012, fz + 0.015, rail - sink), (-0.0080, 0.0080, fz - 0.004, fz + 0.004, rail + 0.0110))),
        ('front_ear-1', box(-0.0080, -0.0055, rail + 0.0105, line + 0.0050, fz - 0.003, fz + 0.003)),
        ('front_ear1', box(0.0055, 0.0080, rail + 0.0105, line + 0.0050, fz - 0.003, fz + 0.003)),
        ('front_post', taper((-0.0014, 0.0014, fz - 0.002, fz + 0.002, rail + 0.0105), (-0.0009, 0.0009, fz - 0.001, fz + 0.002, line)))])


def tall_irons(rail, line, rz, fz, sink=0.003):
    """A ring and an eared post on thin stalks, for a sight line that has to clear a launcher tube the eye would otherwise look along."""
    return (line, rz, fz, [
        ('rear_base', taper((-0.0082, 0.0082, rz - 0.015, rz + 0.012, rail - sink), (-0.0055, 0.0055, rz - 0.004, rz + 0.004, rail + 0.022))),
        ('rear_stalk', box(-0.0030, 0.0030, rail + 0.0215, line - 0.0105, rz - 0.0025, rz + 0.0025)),
        ('rear_ring', ring(line, rz, 0.0115, 0.0060, 0.004)),
        ('front_base', taper((-0.0082, 0.0082, fz - 0.012, fz + 0.015, rail - sink), (-0.0080, 0.0080, fz - 0.004, fz + 0.004, rail + 0.022))),
        ('front_stalk', box(-0.0080, 0.0080, rail + 0.0215, line - 0.0190, fz - 0.0030, fz + 0.0030)),
        ('front_ear-1', box(-0.0080, -0.0055, line - 0.0200, line + 0.0050, fz - 0.003, fz + 0.003)),
        ('front_ear1', box(0.0055, 0.0080, line - 0.0200, line + 0.0050, fz - 0.003, fz + 0.003)),
        ('front_post', taper((-0.0014, 0.0014, fz - 0.002, fz + 0.002, line - 0.0200), (-0.0009, 0.0009, fz - 0.001, fz + 0.002, line)))])


# name -> line y, rear mark z, front mark z, parts [(node name, shape)]; numbers come from top profiles of the model itself.
SPECS = {
    # Folding irons for the lane W guns: DVL10 on the receiver rail, MGL M32 on the flat top rail, Stinger on the tube's sight rail.
    'dvl10': rail_irons(0.0860, -0.085, -0.200),
    'mgl_m32': rail_irons(0.1140, -0.100, -0.232),
    # Javelin: the command launch unit has no open sight and its eyepiece is solid: a ring and an eared post on stalks over the unit.
    'javelin': tall_irons(0.4755, 0.5050, -0.014, -0.066, sink=0.008),
    'stinger': tall_irons(0.1500, 0.2550, 0.070, -0.170),
    # M590A1 ghost ring on the receiver (top 0.0629) and a winged front blade over the barrel end (top 0.0587).
    'm590a1': (0.0810, -0.105, -0.694, [
        ('rear_base', taper((-0.0090, 0.0090, -0.118, -0.092, 0.0604), (-0.0050, 0.0050, -0.109, -0.101, 0.0742))),
        ('rear_ring', ring(0.0810, -0.105, 0.0084, 0.0050, 0.004)),
        ('rear_ear-1', box(-0.0128, -0.0100, 0.0565, 0.0880, -0.114, -0.096)),
        ('rear_ear1', box(0.0100, 0.0128, 0.0565, 0.0880, -0.114, -0.096)),
        ('front_base', taper((-0.0070, 0.0070, -0.703, -0.685, 0.0555), (-0.0062, 0.0062, -0.699, -0.689, 0.0660))),
        ('front_ear-1', box(-0.0062, -0.0042, 0.0655, 0.0855, -0.697, -0.691)),
        ('front_ear1', box(0.0042, 0.0062, 0.0655, 0.0855, -0.697, -0.691)),
        ('front_post', taper((-0.0012, 0.0012, -0.696, -0.692, 0.0655), (-0.0009, 0.0009, -0.695, -0.692, 0.0788))),
        ('front_bead', taper((-0.0009, 0.0009, -0.695, -0.692, 0.0786), (-0.0008, 0.0008, -0.695, -0.692, 0.0810)))]),
    # FAMAS G2: the source F1 lost its sights with the rebuild; a ring and an eared post on stalks from the carry handle's channel (0.113).
    'famas_g2': tall_irons(0.112, 0.152, 0.000, -0.200),
    'bren2': (0.148, 0.033, -0.300, []),
    'mpx': (0.119, 0.046, -0.154, []),
    # The M27's own flip-up irons.
    'm27': (0.1365, -0.003, -0.463, []),
    'm250': (0.162, 0.015, -0.445, []),
    # The NG's own diopter and front post.
    'negev_ng7': (0.130, 0.039, -0.426, []),
    'sr25': (0.141, 0.013, -0.488, []),
    'mk14_ebr': rail_irons(0.0995, -0.085, -0.215),
    'mcx_rattler': (0.137, -0.010, -0.220, []),
    'm7': rail_irons(0.1059, 0.020, -0.400),
    'scar_h': (0.1585, 0.030, -0.412, []),  # own folding irons: rear aperture, post under the gas-block hood
    # Service pistol (Poly Haven): its own front blade at the muzzle (tip 0.0752 at z -0.205) lies under its rear block
    # (top 0.0757 at z -0.022). Two shoulders on the block and a bead on the blade put one line over the slide.
    'pistol_ph': (0.0770, -0.022, -0.205, notch(-0.022, 0.0655, 0.0770, 0.0018, 0.0060, 0.006) + [
        ('front_bead', taper((-0.0011, 0.0011, -0.2065, -0.2035, 0.0675), (-0.0010, 0.0010, -0.2060, -0.2035, 0.0770)))]),
    # Own rib top (0.0292 at z -0.020) and own front blade (tip 0.0291 at z -0.083): marks only.
    'derringer': (0.0291, -0.020, -0.083, []),
    # Own hammer spur (top 0.047 at z 0.003) and own front blade (tip 0.045 at z -0.247), at x 0.0014 (SIGHT_X). The blade is a
    # 1.8 mm sliver, one pixel wide aimed: a ramp on the barrel round it, with a post and a brass tip up to the line, which
    # is 1.6 mm over the blade so the cylinder (top 0.039) stays a degree under it from the row's eye relief.
    'revolver': (0.0476, 0.003, -0.245, [
        ('front_ramp', taper((-0.0014, 0.0042, -0.2500, -0.2250, 0.0395), (-0.0008, 0.0036, -0.2490, -0.2380, 0.0430))),
        ('front_post', taper((-0.0006, 0.0034, -0.2480, -0.2420, 0.0425), (-0.0005, 0.0033, -0.2480, -0.2420, 0.0469))),
        ('front_bead', taper((-0.0004, 0.0032, -0.2478, -0.2422, 0.0466), (-0.0003, 0.0031, -0.2478, -0.2422, 0.0476)))]),
    # Own hooded front sight (hood centre 0.1198 at z -0.340, post tip 0.1197). Its post is 1.2 mm wide, a pixel or two aimed: a wider
    # post with a brass tip covers it. The source's rear drum is left out by build_smg.py; a ghost ring on the receiver frames the hood.
    'smg': (0.1198, 0.004, -0.340, [
        ('rear_base', taper((-0.0090, 0.0090, -0.004, 0.014, 0.1020), (-0.0065, 0.0065, 0.000, 0.008, 0.1080))),
        ('rear_ring', ring(0.1198, 0.004, 0.0142, 0.0116, 0.006)),
        ('front_post', taper((-0.0030, 0.0030, -0.3465, -0.3345, 0.1085), (-0.0024, 0.0024, -0.3440, -0.3345, 0.1175))),
        ('front_bead', taper((-0.0024, 0.0024, -0.3440, -0.3345, 0.1173), (-0.0022, 0.0022, -0.3440, -0.3345, 0.1198)))]),
    # Own U-notch leaf (bottom 0.075, ears to 0.093 at z -0.098) and own front post (tip 0.0822 at z -0.140), both at x 0.0063
    # (SIGHT_X): marks only. Marked at x 0 the aim looked past the post's left side.
    'machine_pistol': (0.0822, -0.098, -0.140, []),
    # Its scope and holographic sight are gone (seat_loose_parts.sh), which leaves its own folding notch (floor 0.1512, ears
    # 0.1541 at z 0.012) and own hooded front post (tip 0.1534 at z -0.281), both at x 0.0100 (SIGHT_X): a brass tip.
    'bullpup': (0.1536, 0.012, -0.281, [
        ('front_bead', taper((0.0088, 0.0112, -0.2830, -0.2795, 0.1500), (0.0089, 0.0111, -0.2830, -0.2795, 0.1536)))]),
    # Own rear peep (top 0.0786 at z 0.03) and own front post in its ears (0.073 at z -0.41): marks only, on the peep centre.
    'burst_rifle': (0.0720, 0.033, -0.410, []),
    # Own rear drum (top 0.1123 at z 0.01) and own hooded front post (hood 0.1257 at z -0.54): a brass tip on the post,
    # whose own 1 px of grey read as an empty ring.
    'battle_rifle': (0.1120, 0.012, -0.535, [
        ('front_bead', taper((-0.0014, 0.0014, -0.5362, -0.5338, 0.1092), (-0.0012, 0.0012, -0.5360, -0.5338, 0.1120)))]),
    # Flat-top rail (0.0858 from z -0.06 to -0.005) and a low gas block (0.0731 at z -0.39): a peep on a rail base and a
    # post on a tower over the block.
    'carbine': (0.1000, -0.030, -0.392, [
        ('rear_base', taper((-0.0090, 0.0090, -0.040, -0.020, 0.0840), (-0.0070, 0.0070, -0.038, -0.022, 0.0945))),
        ('rear_ring', ring(0.1000, -0.030, 0.0060, 0.0026, 0.005)),
        ('front_tower', taper((-0.0035, 0.0035, -0.400, -0.384, 0.0560), (-0.0030, 0.0030, -0.398, -0.386, 0.0900))),
        ('front_post', taper((-0.0012, 0.0012, -0.394, -0.388, 0.0890), (-0.0008, 0.0008, -0.393, -0.388, 0.1000)))]),
    # Own tangent rear leaf (top 0.0772 at z -0.174, a slot two pixels wide) and own hooded front post (tip 0.0721 at z -0.550).
    # Shoulders on the leaf make a 6.8 mm notch, just wider than the row's `iron_cut` at its eye relief, and a cap seated down
    # in the post takes its tip up to them. The hump at z -0.225 (top 0.0744) stays 1 degree under the line.
    'rifle': (0.0825, -0.174, -0.550, [
        ('rear_notch-1', box(-0.0115, -0.0034, 0.0725, 0.0825, -0.1752, -0.1732)),
        ('rear_notch1', box(0.0034, 0.0115, 0.0725, 0.0825, -0.1752, -0.1732)),
        ('front_post', taper((-0.0020, 0.0020, -0.5520, -0.5485, 0.0660), (-0.0017, 0.0017, -0.5515, -0.5485, 0.0805))),
        ('front_bead', taper((-0.0017, 0.0017, -0.5515, -0.5485, 0.0803), (-0.0016, 0.0016, -0.5515, -0.5485, 0.0825)))]),
    # Own rear leaf (peep 0.160-0.176, centre 0.168 at z -0.151) and own front post (tip 0.162 at z -0.682, between ears at
    # 0.156): a cap seated down in the post lifts its tip to the peep centre.
    'lmg': (0.1680, -0.151, -0.682, [
        ('front_post', taper((-0.0018, 0.0018, -0.6835, -0.6805, 0.1550), (-0.0022, 0.0022, -0.6830, -0.6810, 0.1650))),
        ('front_bead', taper((-0.0022, 0.0022, -0.6830, -0.6810, 0.1648), (-0.0021, 0.0021, -0.6830, -0.6810, 0.1680))),
        # The rear sight's windage knob is modelled 0.6 mm off its frame: a pin, so it does not hang there.
        ('rear_knob_pin', box(0.0090, 0.0105, 0.1755, 0.1805, -0.1540, -0.1490))]),
    # Own hooded rear aperture (centre 0.32 at z 0.364) and own front post between guard ears (tip 0.316 at z -0.400), both
    # widened by seat_loose_parts.sh so the peep needs no cut: a brass tip takes the post up to the line.
    # M249: its own rear aperture and hooded front post, both built by build_modern_heavy.py over the cover rail: marks only.
    'm249': (0.1670, 0.042, -0.520, []),
    # PKP: its own rear leaf notch stays; a bead takes the front post (0.109) up to the line inside its hood ears.
    'pkp': (0.1148, -0.099, -0.770, [
        ('front_bead', taper((-0.0012, 0.0012, -0.7715, -0.7685, 0.1020), (-0.0007, 0.0007, -0.7712, -0.7688, 0.1148)))]),
    # M4A1: its own rear aperture (clear 0.130 to 0.1335) stays; the thin front post (tip 0.127) is carried up to the line inside its ears.
    # HK416 A5: its own flip-up pair (rear aperture and front post tip both 0.1332): marks only.
    # AUG A3 and RFB: flat top rails, their scopes dropped.
    # VSS: its own leaf (notch 0.0755 at z -0.30) and front post (0.0767 at z -0.557): marks only.
    'vss': (0.0770, -0.300, -0.557, []),
    # M1014: its own ghost ring (centre 0.0832 at z -0.070) and own front post between ears (tip 0.0838 at z -0.665): marks only.
    'm1014': (0.0833, -0.070, -0.665, []),
    # Saiga-12K: a notch on its own rear leaf (top 0.0946 at z -0.230) and a bead on its own front post (tip 0.0958 at z -0.458).
    'saiga12k': (0.0990, -0.230, -0.458, notch(-0.230, 0.0900, 0.0990, 0.0016, 0.0062, 0.004) + [
        ('front_bead', taper((-0.0012, 0.0012, -0.4595, -0.4565, 0.0915), (-0.0007, 0.0007, -0.4592, -0.4568, 0.0990)))]),
    'g28': rail_irons(0.1122, 0.000, -0.560, sink=0.0115),  # deep rail slots
    'aug_a3': rail_irons(0.0967, 0.040, -0.170),
    'vector45': rail_irons(0.0680, 0.020, -0.255, sink=0.010),
    'mp7a2': rail_irons(0.1010, 0.11, -0.13, sink=0.004),
    'apc9k': rail_irons(0.1228, -0.02, -0.24, sink=0.004),
    'p90': rail_irons(0.1158, -0.015, -0.142, sink=0.006),
    # Own front blade (tip 0.0617 at z -0.148); shoulders raise the rear notch (ears 0.058 at z 0.024) to it.
    'five_seven': (0.0617, 0.024, -0.148, notch(0.024, 0.0540, 0.0617, 0.0017, 0.0070, 0.006)),
    # Own front post (tip 0.066 at z -0.172) and own rear notch (ears 0.067 at z 0.025): marks only.
    'mk23': (0.0660, 0.025, -0.172, []),
    'm17': (0.0590, 0.044, -0.127, []),
    # Own front blade on the fixed barrel and own rear notch on the slide: marks only.
    'desert_eagle': (0.0811, 0.010, -0.200, []),
    'rhino60': (0.0697, -0.022, -0.200, []),
    # Own front post and own rear tangent leaf: marks only.
    'vityaz': (0.0940, -0.192, -0.356, []),
    'rfb': rail_irons(0.1012, -0.010, -0.200),
    'hk416a5': (0.1332, 0.0095, -0.445, []),
    'm4a1': (0.1317, 0.002, -0.3686, [
        ('front_post', taper((-0.0009, 0.0009, -0.3694, -0.3678, 0.1190), (-0.0008, 0.0008, -0.3693, -0.3678, 0.1317)))]),
    # AK-12: the front post (tip 0.1224 between its hood ears) stays; a notch on the rear leaf (flat top 0.118) brings the eye to it.
    'ak12': (0.1224, 0.002, -0.472, notch(0.002, 0.1120, 0.1224, 0.0014, 0.0042, 0.003)),
    # Flip-up irons on the full-length top rail (0.0757 at mid gun, 0.0702 at the fore end: the bases clamp 19 mm down over its sides).
    'axmc': rail_irons(0.068, -0.270, -0.865, sink=0.020),
    'mrad': rail_irons(0.0775, -0.075, -0.590, sink=0.019),
    'm107a1': (0.1250, -0.035, -0.463, [
        ('front_bead', taper((-0.0012, 0.0012, -0.4645, -0.4615, 0.1002), (-0.0007, 0.0007, -0.4642, -0.4618, 0.1250)))]
     + notch(-0.035, 0.1002, 0.1250, 0.0030, 0.0090, 0.0060)),
    'quad_rocket_launcher': (0.3200, 0.364, -0.400, [
        ('front_bead', taper((-0.0038, 0.0038, -0.4030, -0.3970, 0.3140), (-0.0036, 0.0036, -0.4028, -0.3970, 0.3200)))]),
    # Own flip-up rear peep (centre 0.209 at z 0.008, hole bored to 11 mm by seat_loose_parts.sh). Its own front post (tip 0.178 at z -0.456) stands under the top rail
    # (0.187), out of sight from the peep: a post on a tower at the rail's front end takes the line.
    'grenade_launcher': (0.2090, 0.008, -0.330, [
        ('front_tower', taper((-0.0060, 0.0060, -0.338, -0.322, 0.1775), (-0.0030, 0.0030, -0.334, -0.326, 0.2000))),
        ('front_post', taper((-0.0023, 0.0023, -0.333, -0.327, 0.1990), (-0.0022, 0.0022, -0.3325, -0.327, 0.2060))),
        ('front_bead', taper((-0.0022, 0.0022, -0.332, -0.3275, 0.2055), (-0.0020, 0.0020, -0.332, -0.3275, 0.2090)))]),
    # RPG-7 (paolinorenzo): own left-side leaf (opening 0.163-0.174 at z 0.02) and own hooded front post (tip 0.1645 at z
    # -0.366), both at x -0.036 (SIGHT_X). Marked at x 0 the aim looked over empty air beside them. The line runs through the leaf's
    # opening, over its plate: the post, a sliver that ended level with the plate, gets a wider cap and a brass tip.
    'rocket_launcher': (0.1690, 0.020, -0.366, [
        ('front_post', taper((-0.0377, -0.0343, -0.3685, -0.3635, 0.1590), (-0.0374, -0.0346, -0.3680, -0.3635, 0.1670))),
        ('front_bead', taper((-0.0374, -0.0346, -0.3680, -0.3635, 0.1668), (-0.0373, -0.0347, -0.3680, -0.3635, 0.1690)))]),
    # AA-12 (Naudaff3D): own front post (tip 0.138 at z -0.44) and rear block (top 0.129 at z 0.06): marks only.
    'drum_shotgun': (0.1350, 0.060, -0.440, []),
    # Plasma rifle (Manny Ruiz): own rear scope block (top 0.127 at z 0.16) and front fin (0.098 at z -0.32): marks only.
    'plasma_rifle': (0.3320, -0.050, -0.545, []),
    # Remington 870 (8sianDude): receiver top 0.0721 (strip 7 mm wide, z -0.152 to -0.007), own front blade (tip 0.0751 at z -0.626).
    # A ghost ring at the back of the receiver: a notch 0.5 mm wide out at z -0.100 was a sight picture of a few pixels, while a
    # ring here stands close to the eye without the gun coming nearer. The line is high so the gun and gloves drop away under it.
    'pump_shotgun': (0.0880, -0.012, -0.626, [
        ('rear_base', taper((-0.0080, 0.0080, -0.020, -0.004, 0.0690), (-0.0060, 0.0060, -0.017, -0.007, 0.0732))),
        ('rear_ring', ring(0.0880, -0.012, 0.0172, 0.0140, 0.006)),
        ('front_post', taper((-0.0045, 0.0045, -0.6275, -0.6205, 0.0640), (-0.0035, 0.0035, -0.6270, -0.6205, 0.0850))),
        ('front_bead', taper((-0.0035, 0.0035, -0.6270, -0.6205, 0.0848), (-0.0032, 0.0032, -0.6270, -0.6205, 0.0880)))]),
    # Glock 18C (own model): its own notch and post, marks only.
    'glock18c': (0.0625, 0.038, -0.128, []),
    'm2010': rail_irons(0.0735, 0.010, -0.485, sink=0.009),
    # Carl Gustaf M4 (own model): its own folding irons on the left of the tube (SIGHT_X): marks only.
    'carl_gustaf': (0.1520, -0.045, -0.335, []),
    'm26_mass': rail_irons(0.083, 0.030, -0.215, sink=0.015),
    'ksg': rail_irons(0.0895, 0.110, -0.335, sink=0.017),
}

# A model whose own sights stand beside its centre plane: the x its line, its samples and its marks take.
SIGHT_X = {'javelin': 0.100, 'carl_gustaf': -0.060, 'rocket_launcher': -0.036, 'bullpup': 0.0100, 'machine_pistol': 0.0063, 'revolver': 0.0014, 'm249': 0.0018}
# Of those, the ones whose parts are written about x 0 (the others write the x into their own coordinates).
BUILT_BESIDE = ('javelin',)


def load(path):
    b = open(path, 'rb').read()
    jl = struct.unpack_from('<I', b, 12)[0]
    j = json.loads(b[20:20 + jl])
    return j, bytearray(b[20 + jl + 8:])


def save(path, j, bin_):
    while len(bin_) % 4:
        bin_.append(0)
    j['buffers'] = [{'byteLength': len(bin_)}]
    js = json.dumps(j, separators=(',', ':')).encode()
    js += b' ' * (-len(js) % 4)
    out = struct.pack('<III', 0x46546C67, 2, 28 + len(js) + len(bin_))
    out += struct.pack('<II', len(js), 0x4E4F534A) + js + struct.pack('<II', len(bin_), 0x004E4942) + bytes(bin_)
    open(path, 'wb').write(out)


def strip(j, bin_):
    """Drop the added sight nodes and everything only they used, then compact the buffer."""
    keep = [i for i, n in enumerate(j['nodes']) if not n.get('name', '').startswith(STRIP)]
    nmap = {o: k for k, o in enumerate(keep)}
    j['nodes'] = [j['nodes'][i] for i in keep]
    for n in j['nodes']:
        if 'children' in n:
            n['children'] = [nmap[c] for c in n['children'] if c in nmap]
    for s in j['scenes']:
        s['nodes'] = [nmap[c] for c in s['nodes'] if c in nmap]
    used = sorted({n['mesh'] for n in j['nodes'] if 'mesh' in n})
    mmap = {o: k for k, o in enumerate(used)}
    j['meshes'] = [j['meshes'][i] for i in used]
    for n in j['nodes']:
        if 'mesh' in n:
            n['mesh'] = mmap[n['mesh']]
    acc = set()
    for m in j['meshes']:
        for p in m['primitives']:
            acc |= set(p['attributes'].values())
            if 'indices' in p:
                acc.add(p['indices'])
            for t in p.get('targets', []):
                acc |= set(t.values())
    for s in j.get('skins', []):
        if 'inverseBindMatrices' in s:
            acc.add(s['inverseBindMatrices'])
    for a in j.get('animations', []):
        for sm in a['samplers']:
            acc |= {sm['input'], sm['output']}
    acc = sorted(acc)
    amap = {o: k for k, o in enumerate(acc)}
    j['accessors'] = [j['accessors'][i] for i in acc]

    def remap_acc(d):
        return {k: amap[v] for k, v in d.items()}
    for m in j['meshes']:
        for p in m['primitives']:
            p['attributes'] = remap_acc(p['attributes'])
            if 'indices' in p:
                p['indices'] = amap[p['indices']]
            if 'targets' in p:
                p['targets'] = [remap_acc(t) for t in p['targets']]
    for s in j.get('skins', []):
        if 'inverseBindMatrices' in s:
            s['inverseBindMatrices'] = amap[s['inverseBindMatrices']]
    for a in j.get('animations', []):
        for sm in a['samplers']:
            sm['input'], sm['output'] = amap[sm['input']], amap[sm['output']]
    views = sorted({a['bufferView'] for a in j['accessors'] if 'bufferView' in a} | {im['bufferView'] for im in j.get('images', []) if 'bufferView' in im})
    out = bytearray()
    vmap = {}
    for k, o in enumerate(views):
        bv = j['bufferViews'][o]
        while len(out) % 4:
            out.append(0)
        start = bv.get('byteOffset', 0)
        chunk = bin_[start:start + bv['byteLength']]
        bv['byteOffset'] = len(out)
        out += chunk
        vmap[o] = k
    j['bufferViews'] = [j['bufferViews'][i] for i in views]
    for a in j['accessors']:
        if 'bufferView' in a:
            a['bufferView'] = vmap[a['bufferView']]
    for im in j.get('images', []):
        if 'bufferView' in im:
            im['bufferView'] = vmap[im['bufferView']]
    mats = sorted({p['material'] for m in j['meshes'] for p in m['primitives'] if 'material' in p})
    if len(mats) < len(j.get('materials', [])):
        # Drop every unused material: the stripped sight material (the rebuilt parts recreate exactly one) and the source
        # materials a texture bake leaves in the list after it merged their faces into one atlas.
        xmap = {o: k for k, o in enumerate(mats)}
        j['materials'] = [j['materials'][i] for i in mats]
        for m in j['meshes']:
            for p in m['primitives']:
                if 'material' in p:
                    p['material'] = xmap[p['material']]
    return out


def world_tris(j, bin_):
    def acc(i):
        a = j['accessors'][i]
        bv = j['bufferViews'][a['bufferView']]
        off = bv.get('byteOffset', 0) + a.get('byteOffset', 0)
        n = {'VEC3': 3, 'SCALAR': 1}[a['type']]
        fmt = {5126: 'f', 5123: 'H', 5125: 'I', 5121: 'B'}[a['componentType']]
        stride = bv.get('byteStride', struct.calcsize(fmt) * n)
        return [struct.unpack_from('<' + fmt * n, bin_, off + k * stride) for k in range(a['count'])]

    def mat(n):
        if 'matrix' in n:
            m = n['matrix']
            return [[m[c * 4 + r] for c in range(4)] for r in range(4)]
        t, (x, y, z, w), s = n.get('translation', [0, 0, 0]), n.get('rotation', [0, 0, 0, 1]), n.get('scale', [1, 1, 1])
        R = [[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
             [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]
        return [[R[i][k] * s[k] for k in range(3)] + [t[i]] for i in range(3)] + [[0, 0, 0, 1]]
    out = []

    def walk(ni, P):
        n = j['nodes'][ni]
        L = mat(n)
        M = [[sum(P[i][k] * L[k][c] for k in range(4)) for c in range(4)] for i in range(4)]
        if 'mesh' in n:
            for p in j['meshes'][n['mesh']]['primitives']:
                vs = [tuple(M[i][0] * v[0] + M[i][1] * v[1] + M[i][2] * v[2] + M[i][3] for i in range(3)) for v in acc(p['attributes']['POSITION'])]
                idx = [i[0] for i in acc(p['indices'])] if 'indices' in p else list(range(len(vs)))
                out.extend((vs[idx[k]], vs[idx[k + 1]], vs[idx[k + 2]]) for k in range(0, len(idx) - 2, 3))
        for c in n.get('children', []):
            walk(c, M)
    for r in j['scenes'][j.get('scene', 0)]['nodes']:
        walk(r, [[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1]])
    return out


def top_at(T, x, z):
    best = None
    for a, b, c in T:
        d = (b[2] - c[2]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[2] - c[2])
        if abs(d) < 1e-12:
            continue
        l1 = ((b[2] - c[2]) * (x - c[0]) + (c[0] - b[0]) * (z - c[2])) / d
        l2 = ((c[2] - a[2]) * (x - c[0]) + (a[0] - c[0]) * (z - c[2])) / d
        l3 = 1 - l1 - l2
        if min(l1, l2, l3) >= -1e-9:
            y = l1 * a[1] + l2 * b[1] + l3 * c[1]
            best = y if best is None else max(best, y)
    return best


def hits_at(T, x, z):
    """[(y, normal y)] where the vertical line at (x, z) crosses the model; the normal comes from the glTF (CCW) winding."""
    out = []
    for a, b, c in T:
        d = (b[2] - c[2]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[2] - c[2])
        if abs(d) < 1e-12:
            continue
        l1 = ((b[2] - c[2]) * (x - c[0]) + (c[0] - b[0]) * (z - c[2])) / d
        l2 = ((c[2] - a[2]) * (x - c[0]) + (a[0] - c[0]) * (z - c[2])) / d
        l3 = 1 - l1 - l2
        if min(l1, l2, l3) >= -1e-9:
            ny = (b[2] - a[2]) * (c[0] - a[0]) - (b[0] - a[0]) * (c[2] - a[2])
            out.append((l1 * a[1] + l2 * b[1] + l3 * c[1], ny))
    return out


def line_clear(T, z, line, gap=0.003, x=0.0):
    """True when the sight line at z is in open air: nothing within `gap` of it, and the nearest surface above it (a carry
    handle, a hood) faces down, so the line runs under the part rather than through the body."""
    hits = hits_at(T, x, z)
    if any(abs(y - line) < gap for y, _ in hits):
        return False
    above = [h for h in hits if h[0] > line]
    return not above or min(above)[1] < 0


def faces(shape):
    """[(polygon verts, outward hint)]"""
    if shape[0] == 'frustum':
        (bx0, bx1, bz0, bz1, by), (tx0, tx1, tz0, tz1, ty) = shape[1], shape[2]
        b = [(bx0, by, bz0), (bx1, by, bz0), (bx1, by, bz1), (bx0, by, bz1)]
        t = [(tx0, ty, tz0), (tx1, ty, tz0), (tx1, ty, tz1), (tx0, ty, tz1)]
        c = [sum(v[i] for v in b + t) / 8 for i in range(3)]
        polys = [b, t] + [[b[i], b[(i + 1) % 4], t[(i + 1) % 4], t[i]] for i in range(4)]
        return [(p, [sum(v[i] for v in p) / len(p) - c[i] for i in range(3)]) for p in polys]
    _, cy, cz, ro, ri, depth = shape
    seg = 28
    out = []
    for i in range(seg):
        a0, a1 = 2 * math.pi * i / seg, 2 * math.pi * (i + 1) / seg
        am = (a0 + a1) / 2
        rad = (math.cos(am), math.sin(am), 0)

        def p(r, a, z):
            return (r * math.cos(a), cy + r * math.sin(a), z)
        zb, zf = cz + depth / 2, cz - depth / 2
        out.append(([p(ro, a0, zb), p(ro, a1, zb), p(ro, a1, zf), p(ro, a0, zf)], rad))
        out.append(([p(ri, a0, zb), p(ri, a1, zb), p(ri, a1, zf), p(ri, a0, zf)], [-v for v in rad]))
        out.append(([p(ro, a0, zb), p(ro, a1, zb), p(ri, a1, zb), p(ri, a0, zb)], (0, 0, 1)))
        out.append(([p(ro, a0, zf), p(ro, a1, zf), p(ri, a1, zf), p(ri, a0, zf)], (0, 0, -1)))
    return out


def sub(a, b):
    return [a[i] - b[i] for i in range(3)]


def cross(a, b):
    return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]


def flat(shape):
    """Flat-shaded triangle soup: positions, normals."""
    if shape[0] == 'beside':
        P, N = flat(shape[2])
        return [[v[0] + shape[1], v[1], v[2]] for v in P], N
    P, N = [], []
    for poly, hint in faces(shape):
        n = [0.0, 0.0, 0.0]
        for k in range(1, len(poly) - 1):
            n = [n[i] + cross(sub(poly[k], poly[0]), sub(poly[k + 1], poly[0]))[i] for i in range(3)]
        if sum(n[i] * hint[i] for i in range(3)) < 0:
            poly = poly[::-1]
            n = [-v for v in n]
        L = math.sqrt(sum(v * v for v in n)) or 1.0
        n = [v / L for v in n]
        for k in range(1, len(poly) - 1):
            for v in (poly[0], poly[k], poly[k + 1]):
                P.append(v)
                N.append(n)
    return P, N


def footprint(shape):
    if shape[0] == 'beside':
        y, feet = footprint(shape[2])
        return y, [(x + shape[1], z) for x, z in feet]
    if shape[0] == 'frustum':
        x0, x1, z0, z1, y = shape[1]
        return y, [(x, z) for x in (x0, (x0 + x1) / 2, x1) for z in (z0, (z0 + z1) / 2, z1)]
    return None, []


def add_parts(j, bin_, parts, T, name, seated=True):
    """[param seated] false for a part that hangs under the model, which has no top to stand on."""
    mi = len(j['materials'])
    j['materials'].append({'name': 'sight_metal', 'pbrMetallicRoughness': {'baseColorFactor': [0.035, 0.035, 0.04, 1.0], 'metallicFactor': 0.3, 'roughnessFactor': 0.75}})
    if any(p.startswith('front_bead') for p, _ in parts):
        j['materials'].append({'name': 'sight_bead', 'emissiveFactor': [0.09, 0.065, 0.02],
                               'pbrMetallicRoughness': {'baseColorFactor': [0.86, 0.64, 0.28, 1.0], 'metallicFactor': 1.0, 'roughnessFactor': 0.3}})
    for pname, shape in parts:
        y0, feet = footprint(shape)
        for x, z in feet if seated else []:
            top = top_at(T, x, z)
            if top is None or y0 > top + 0.0005:
                sys.exit('%s: %s floats at (%.4f, %.4f): bottom %.4f, model top %s' % (name, pname, x, z, y0, top))
        P, N = flat(shape)
        T.extend((P[k], P[k + 1], P[k + 2]) for k in range(0, len(P), 3))  # later parts may seat on this one
        while len(bin_) % 4:
            bin_.append(0)
        pv = len(j['bufferViews'])
        for arr in (P, N):
            off = len(bin_)
            for v in arr:
                bin_ += struct.pack('<3f', *v)
            j['bufferViews'].append({'buffer': 0, 'byteOffset': off, 'byteLength': len(arr) * 12, 'target': 34962})
        pa = len(j['accessors'])
        j['accessors'].append({'bufferView': pv, 'componentType': 5126, 'count': len(P), 'type': 'VEC3',
                               'min': [min(v[i] for v in P) for i in range(3)], 'max': [max(v[i] for v in P) for i in range(3)]})
        j['accessors'].append({'bufferView': pv + 1, 'componentType': 5126, 'count': len(N), 'type': 'VEC3'})
        mat = mi + 1 if pname.startswith('front_bead') else mi
        j['meshes'].append({'name': pname, 'primitives': [{'attributes': {'POSITION': pa, 'NORMAL': pa + 1}, 'material': mat}]})
        j['nodes'].append({'name': pname, 'mesh': len(j['meshes']) - 1})
        j['scenes'][0]['nodes'].append(len(j['nodes']) - 1)


## Spacing of the sight-line clearance samples, metres.
STEP = 0.0005
## Near a station the sight's own post, hood or leaf is not body: within ZONE metres of it, up to OWN_RISE above the line.
ZONE = 0.025
OWN_RISE = 0.015
## Where the line runs through the model's solid on purpose, by name: the z range (rear to front) the view's sight cut
## (aw_sight_cut.gd) hollows out when aimed, held by aw_selftest_centre. The LMG's top cover has a 20 mm lip across the
## line (z -0.265 to -0.276); the 19-station sampling never saw it.
CUT_THROUGH = {'lmg': (-0.2765, -0.2645)}


def run(path, name):
    line, rz, fz, parts = SPECS[name]
    x = SIGHT_X.get(name, 0.0)
    if name in BUILT_BESIDE:
        parts = beside(x, parts)
    j, bin_ = load(path)
    bin_ = strip(j, bin_)
    T = world_tris(j, bin_)
    # The sight line must clear the model between the stations, or the gun's own body sits in the picture. Sampled every
    # STEP metres along the whole line (19 stations missed the LMG's lip), over the triangles that cross the centre plane.
    # Within ZONE of a station the sight's own post, hood or leaf may rise OWN_RISE above the line.
    plane = [t for t in T if min(v[0] for v in t) <= x + 1e-9 and max(v[0] for v in t) >= x - 1e-9]
    n = max(2, int(abs(fz - rz) / STEP))
    through = CUT_THROUGH.get(name)
    for i in range(1, n):
        z = rz + (fz - rz) * i / n
        top = top_at(plane, x, z)
        if top is None or top <= line + 0.0005 or line_clear(plane, z, line, x=x):
            continue
        if min(abs(z - rz), abs(z - fz)) < ZONE and top <= line + OWN_RISE:
            continue
        if through is not None and through[0] <= z <= through[1]:
            continue
        sys.exit('%s: model top %.4f at z %.4f is above the sight line %.4f' % (name, top, z, line))
    if parts:
        add_parts(j, bin_, parts, T, name)
    for mark, z in (('sight_rear', rz), ('sight_front', fz)):
        j['nodes'].append({'name': mark, 'translation': [x, line, z]})
        j['scenes'][0]['nodes'].append(len(j['nodes']) - 1)
    if name in BORE:
        j['nodes'].append({'name': 'muzzle_bore', 'translation': list(BORE[name])})
        j['scenes'][0]['nodes'].append(len(j['nodes']) - 1)
    save(path, j, bin_)
    print('SIGHTED %s line y %.4f rear z %.3f front z %.3f parts %s' % (name, line, rz, fz, ','.join(p for p, _ in parts) or 'own'))


if __name__ == '__main__':
    dst, names = sys.argv[1], sys.argv[2:] or list(SPECS)
    for n in names:
        run(os.path.join(dst, n + '.glb'), n)
