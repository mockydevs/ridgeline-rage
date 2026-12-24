"""A head made like a designed one: its shape moved until it has the proportions of the design, and the
pictures of the design (front and left side) laid on its skin.

Points of the face are given in views of the model as it is without this (1000 px = 0.28 m, middle at MIDDLE)
and in the pictures of the design. Those with two places in the design are pairs; the second is on the right."""
import os

import bpy
import numpy as np

PX = 0.28 / 1000
DESIGNS = {
    "man": {
        "folder": "P01", "skin": "designed_male", "shoes": ("sneakers_white", (0.90, 0.90, 0.89)), "middle": (0.0566, 1.6216), "scale": 1.5, "eyes": (537, 603), "level": 417,
        "front": [
            ((392, 417), (363, 601), (701, 604)), ((440, 419), (443, 613), (628, 616)), ((348, 417), (293, 603), (785, 608)),
            ((392, 402), (363, 574), (701, 578)), ((392, 432), (363, 625), (701, 628)), ((437, 552), (425, 780), (646, 780)),
            ((500, 581), (536, 818)), ((500, 420), (536, 605)), ((412, 649), (398, 953), (678, 953)), ((500, 656), (538, 947)),
            ((500, 622), (538, 888)), ((500, 703), (538, 1012)), ((500, 832), (538, 1222)), ((325, 730), (245, 1080), (822, 1060)),
            ((400, 795), (350, 1170), (735, 1165)), ((272, 590), (177, 880), (865, 880)), ((207, 440), (67, 690), (956, 690)),
            ((225, 392), (100, 617), (930, 620)), ((245, 578), (155, 887), (885, 887)), ((250, 400), (165, 640), (880, 640)),
            ((250, 330), (150, 480), (890, 480)), ((500, 37), (536, 60)), ((312, 780), (195, 1250), (835, 1250), "still"),
        ],
        # The third number is where the point lies across the face in the front view.
        "side": [
            ((122, 548, 500), (25, 745)), ((160, 590, 500), (85, 803)), ((200, 430, 500), (135, 605)), ((183, 330, 500), (118, 490)),
            ((205, 220, 500), (180, 345)), ((262, 140, 500), (245, 215)), ((152, 630, 500), (52, 875)), ((172, 655, 500), (65, 903)),
            ((206, 648, 412), (158, 912)), ((163, 680, 500), (57, 940)), ((190, 770, 500), (78, 1060)), ((240, 808, 500), (150, 1148)),
            ((380, 832, 500), (325, 1130)), ((252, 418, 348), (255, 603)), ((215, 420, 392), (190, 605)), ((207, 545, 437), (158, 765)),
            ((560, 391, 225), (672, 570)), ((525, 580, 245), (607, 815)), ((608, 465, 207), (738, 660)), ((505, 500, 260), (595, 690)),
            ((540, 37, 500), (650, 95)), ((878, 330, 500), (985, 470)), ((780, 690, 500), (880, 940)), ((425, 930, 500), (390, 1290)),
            ((800, 850, 500), (910, 1150)),
        ],
        # m forwards, at heights of the front view
        "forward": [(330, 0.0), (548, 0.0), (630, 0.0025), (680, 0.0045), (770, 0.006), (832, 0.004), (900, 0.0)],
    },
    "woman": {
        "folder": "P02", "skin": "designed_female", "shoes": ("sneakers_cream", (0.86, 0.81, 0.72)), "waves": 0.013, "middle": (0.0332, 1.5179), "scale": 1.485, "eyes": (525, 690), "level": 420,
        "front": [
            ((400, 420), (375, 688), (674, 692)), ((440, 424), (447, 710), (601, 710)), ((357, 417), (300, 686), (750, 690)),
            ((400, 404), (375, 660), (674, 664)), ((400, 436), (375, 718), (674, 720)), ((443, 543), (437, 860), (616, 860)),
            ((500, 565), (527, 897)), ((500, 425), (524, 700)), ((416, 625), (403, 998), (650, 998)), ((500, 632), (527, 1000)),
            ((500, 604), (527, 948)), ((500, 675), (527, 1062)), ((500, 760), (530, 1195)), ((335, 690), (285, 1075), (757, 1078)),
            ((400, 738), (385, 1160), (665, 1160)), ((272, 585), (230, 890), (820, 890)), ((203, 440), (138, 690), (897, 690)),
            ((215, 414), (158, 643), (880, 641)), ((245, 582), (215, 896), (832, 893)), ((245, 415), (185, 650), (850, 650)),
            ((243, 330), (170, 520), (868, 520)), ((500, 37), (527, 120)), ((340, 780), (287, 1200), (750, 1200), "still"),
        ],
        "side": [
            ((147, 522, 500), (36, 845)), ((182, 567, 500), (85, 893)), ((203, 430, 500), (122, 700)), ((207, 330, 500), (105, 550)),
            ((240, 215, 500), (140, 440)), ((315, 118, 500), (245, 290)), ((174, 606, 500), (62, 955)), ((195, 628, 500), (80, 990)),
            ((224, 624, 416), (158, 994)), ((182, 655, 500), (67, 1022)), ((211, 715, 500), (100, 1100)), ((260, 763, 500), (150, 1170)),
            ((380, 768, 500), (325, 1153)), ((268, 425, 357), (240, 705)), ((248, 420, 400), (180, 712)), ((210, 545, 443), (148, 855)),
            ((555, 414, 215), (665, 650)), ((525, 583, 245), (595, 902)), ((598, 480, 203), (728, 740)), ((503, 520, 262), (570, 800)),
            ((540, 37, 500), (560, 160)), ((855, 330, 500), (880, 480)), ((733, 690, 500), (800, 1080)), ((445, 870, 500), (410, 1330)),
            ((760, 850, 500), (830, 1300)),
        ],
        "forward": [(215, 0.0), (330, 0.0025), (430, 0.0), (522, 0.0), (606, 0.002), (655, 0.0034), (715, 0.0048), (763, 0.003), (830, 0.0)],
    },
    "woman2": {
        "folder": "P04", "skin": "designed_dark", "tail": True, "middle": (0.0377, 1.5068), "scale": 1.49, "eyes": (527, 612), "level": 393,
        "front": [
            ((400, 393), (369, 612), (685, 612)), ((437, 397), (440, 629), (613, 629)), ((357, 392), (300, 614), (750, 612)),
            ((400, 378), (369, 585), (685, 585)), ((400, 408), (369, 640), (685, 640)), ((437, 505), (425, 775), (632, 775)),
            ((500, 534), (529, 808)), ((500, 398), (528, 605)), ((418, 598), (405, 934), (652, 932)), ((500, 604), (530, 920)),
            ((500, 567), (530, 857)), ((500, 652), (530, 987)), ((500, 752), (528, 1145)), ((333, 683), (238, 985), (787, 1000)),
            ((400, 735), (340, 1090), (720, 1090)), ((268, 565), (203, 850), (835, 850)), ((205, 430), (120, 625), (912, 630)),
            ((217, 399), (135, 590), (895, 587)), ((237, 568), (190, 850), (848, 852)), ((243, 402), (170, 600), (860, 600)),
            ((241, 320), (150, 480), (880, 480)), ((500, 37), (520, 70)), ((360, 790), (246, 1180), (782, 1180), "still"),
        ],
        "side": [
            ((147, 508, 500), (40, 745)), ((170, 545, 500), (85, 785)), ((207, 390, 500), (130, 610)), ((204, 320, 500), (119, 520)),
            ((240, 215, 500), (155, 395)), ((300, 150, 500), (225, 335)), ((161, 578, 500), (53, 845)), ((180, 602, 500), (75, 872)),
            ((208, 596, 418), (130, 877)), ((167, 625, 500), (55, 900)), ((210, 700, 500), (88, 975)), ((255, 758, 500), (150, 1035)),
            ((375, 770, 500), (310, 1030)), ((270, 395, 357), (238, 615)), ((250, 392, 400), (172, 617)), ((225, 500, 437), (138, 745)),
            ((555, 398, 217), (605, 600)), ((525, 568, 237), (530, 815)), ((600, 465, 205), (657, 650)), ((512, 500, 262), (530, 715)),
            ((540, 37, 500), (600, 190)), ((854, 300, 500), (968, 500)), ((733, 600, 500), (755, 870)), ((430, 850, 500), (355, 1200)),
            ((735, 830, 500), (780, 1200)),
        ],
        "forward": [(215, 0.0), (320, -0.002), (390, 0.0), (508, 0.0), (578, 0.0005), (625, 0.002), (700, 0.005), (758, 0.004), (850, 0.0)],
    },
    "woman3": {
        "folder": "P06", "skin": "designed_olive", "middle": (0.0377, 1.5486), "scale": 1.6, "eyes": (522, 660), "level": 411,
        "front": [
            ((400, 411), (360, 658), (679, 658)), ((438, 414), (437, 680), (609, 680)), ((354, 410), (293, 662), (752, 662)),
            ((400, 395), (360, 628), (679, 628)), ((400, 427), (360, 692), (679, 692)), ((445, 535), (433, 855), (617, 855)),
            ((500, 558), (525, 893)), ((500, 416), (524, 670)), ((417, 617), (402, 1000), (645, 1000)), ((500, 624), (526, 998)),
            ((500, 600), (526, 950)), ((500, 662), (526, 1052)), ((500, 751), (525, 1217)), ((340, 685), (240, 1090), (790, 1085)),
            ((400, 735), (370, 1185), (680, 1185)), ((280, 574), (182, 920), (848, 920)), ((211, 430), (58, 700), (967, 700)),
            ((225, 400), (90, 655), (940, 655)), ((245, 571), (160, 930), (865, 930)), ((253, 404), (165, 660), (858, 660)),
            ((256, 320), (150, 520), (875, 520)), ((500, 37), (520, 90)), ((335, 810), (248, 1250), (775, 1250), "still"),
        ],
        "side": [
            ((148, 515, 500), (50, 840)), ((190, 562, 500), (118, 905)), ((208, 410, 500), (170, 680)), ((208, 320, 500), (163, 550)),
            ((240, 200, 500), (190, 420)), ((310, 118, 500), (250, 290)), ((183, 604, 500), (105, 960)), ((202, 623, 500), (125, 998)),
            ((238, 614, 417), (215, 1007)), ((193, 642, 500), (110, 1030)), ((219, 700, 500), (133, 1135)), ((262, 743, 500), (195, 1210)),
            ((390, 750, 500), (385, 1207)), ((270, 413, 354), (308, 670)), ((253, 412, 400), (245, 672)), ((215, 540, 445), (200, 850)),
            ((560, 397, 225), (790, 673)), ((530, 573, 245), (715, 958)), ((605, 470, 211), (876, 770)), ((522, 510, 265), (710, 810)),
            ((530, 37, 500), (690, 95)), ((851, 330, 500), (1180, 540)), ((742, 650, 500), (950, 1200)), ((455, 870, 500), (470, 1400)),
            ((765, 830, 500), (960, 1330)),
        ],
        "forward": [(200, 0.0), (320, -0.0025), (410, 0.0), (515, 0.0), (604, 0.0), (642, 0.002), (700, 0.005), (743, 0.004), (830, 0.0)],
    },
    "man2": {
        "folder": "P07", "skin": "designed_brown", "middle": (0.0494, 1.5823), "scale": 1.6, "eyes": (526, 625), "level": 397,
        "front": [
            ((397, 397), (360, 625), (692, 625)), ((432, 400), (437, 640), (616, 640)), ((357, 396), (300, 627), (752, 627)),
            ((397, 384), (360, 603), (692, 603)), ((397, 410), (360, 650), (692, 650)), ((445, 535), (415, 830), (640, 830)),
            ((500, 558), (526, 855)), ((500, 402), (526, 635)), ((415, 630), (392, 984), (660, 984)), ((500, 636), (526, 976)),
            ((500, 605), (526, 925)), ((500, 684), (526, 1037)), ((500, 782), (526, 1237)), ((300, 690), (228, 1084), (818, 1084)),
            ((400, 768), (370, 1195), (680, 1195)), ((268, 555), (178, 895), (862, 895)), ((212, 420), (64, 660), (960, 660)),
            ((232, 372), (90, 608), (940, 608)), ((250, 551), (155, 903), (880, 903)), ((255, 375), (160, 640), (870, 640)),
            ((254, 320), (140, 520), (905, 520)), ((500, 37), (526, 75)), ((335, 790), (198, 1280), (830, 1280), "still"),
        ],
        "side": [
            ((132, 530, 500), (38, 765)), ((172, 562, 500), (88, 808)), ((198, 400, 500), (138, 625)), ((185, 320, 500), (122, 565)),
            ((200, 215, 500), (155, 460)), ((255, 140, 500), (205, 360)), ((163, 615, 500), (62, 865)), ((185, 634, 500), (90, 896)),
            ((207, 629, 415), (138, 900)), ((166, 660, 500), (68, 925)), ((183, 720, 500), (90, 1030)), ((235, 783, 500), (150, 1090)),
            ((365, 815, 500), (305, 1095)), ((243, 400, 357), (225, 632)), ((222, 398, 397), (185, 630)), ((188, 543, 445), (148, 772)),
            ((548, 371, 232), (600, 598)), ((505, 553, 250), (535, 832)), ((592, 440, 212), (663, 680)), ((512, 480, 258), (535, 725)),
            ((550, 37, 500), (600, 195)), ((868, 310, 500), (965, 600)), ((720, 710, 500), (800, 960)), ((415, 900, 500), (362, 1250)),
            ((790, 870, 500), (808, 1250)),
        ],
        "forward": [(215, 0.0), (320, -0.002), (400, 0.0), (530, 0.0), (615, 0.0), (660, 0.001), (720, 0.002), (783, 0.002), (880, 0.0)],
    },
    "man3": {
        "folder": "P08", "skin": "designed_bearded", "middle": (0.0533, 1.5929), "scale": 1.6, "eyes": (528, 627), "level": 407,
        "front": [
            ((396, 407), (368, 627), (689, 627)), ((432, 408), (440, 640), (618, 640)), ((351, 407), (300, 630), (755, 630)), ((396, 395), (368, 602), (689, 602)), ((396, 420), (368, 655), (689, 655)),
            ((447, 540), (437, 820), (630, 820)), ((500, 570), (528, 855)), ((500, 410), (528, 635)), ((413, 634), (400, 972), (665, 972)), ((500, 638), (530, 967)),
            ((500, 617), (530, 937)), ((500, 686), (530, 1010)), ((500, 780), (530, 1245)), ((305, 690), (205, 1090), (850, 1090)), ((400, 762), (370, 1205), (690, 1205)),
            ((255, 556), (162, 905), (890, 905)), ((189, 430), (68, 680), (964, 680)), ((210, 377), (95, 612), (945, 612)), ((232, 554), (150, 905), (905, 900)), ((234, 380), (165, 640), (872, 640)),
            ((236, 320), (150, 520), (900, 520)), ((500, 37), (528, 75)), ((312, 770), (195, 1280), (852, 1280), "still"),
        ],
        "side": [
            ((125, 537, 500), (50, 800)), ((172, 570, 500), (95, 845)), ((205, 405, 500), (147, 640)), ((192, 335, 500), (135, 580)), ((205, 235, 500), (170, 480)),
            ((245, 165, 500), (200, 385)), ((182, 618, 500), (105, 918)), ((200, 638, 500), (125, 930)), ((231, 632, 413), (183, 935)), ((189, 663, 500), (108, 955)),
            ((210, 730, 500), (105, 1070)), ((255, 780, 500), (180, 1145)), ((390, 820, 500), (330, 1165)), ((258, 408, 351), (258, 655)), ((240, 408, 396), (213, 652)),
            ((203, 545, 447), (178, 800)), ((567, 378, 210), (652, 616)), ((535, 556, 232), (585, 850)), ((607, 445, 190), (710, 690)), ((530, 480, 245), (580, 745)),
            ((550, 37, 500), (560, 190)), ((875, 350, 500), (965, 620)), ((782, 660, 500), (825, 985)), ((424, 890, 500), (358, 1270)), ((800, 800, 500), (850, 1270)),
        ],
        "forward": [(235, 0.0), (335, -0.002), (407, 0.0), (537, 0.0), (618, 0.0), (663, 0.001), (730, 0.002), (780, 0.002), (880, 0.0)],
    },
    "woman5": {
        "folder": "P05", "skin": "designed_freckled", "middle": (0.0393, 1.5692), "scale": 1.6, "eyes": (516, 641), "level": 424,
        "front": [
            ((394, 424), (358, 640), (675, 640)), ((436, 428), (436, 663), (603, 663)), ((347, 420), (290, 652), (745, 650)), ((394, 407), (358, 612), (675, 612)), ((394, 440), (358, 675), (675, 675)),
            ((443, 545), (435, 840), (603, 840)), ((500, 567), (518, 880)), ((500, 430), (518, 650)), ((413, 632), (402, 990), (636, 990)), ((500, 641), (519, 982)),
            ((500, 618), (519, 942)), ((500, 672), (519, 1037)), ((500, 750), (518, 1198)), ((300, 700), (290, 1090), (745, 1090)), ((400, 748), (400, 1165), (640, 1165)),
            ((270, 590), (212, 890), (820, 890)), ((200, 440), (97, 680), (933, 680)), ((222, 405), (120, 622), (910, 622)), ((240, 588), (185, 890), (840, 890)), ((243, 408), (180, 640), (850, 640)),
            ((243, 320), (150, 520), (875, 520)), ((500, 37), (518, 75)), ((328, 830), (262, 1240), (760, 1240), "still"),
        ],
        "side": [
            ((123, 522, 500), (57, 815)), ((180, 572, 500), (118, 880)), ((198, 410, 500), (160, 650)), ((196, 340, 500), (140, 545)), ((225, 220, 500), (165, 420)),
            ((300, 110, 500), (220, 300)), ((178, 618, 500), (104, 940)), ((200, 638, 500), (130, 980)), ((237, 630, 413), (230, 990)), ((195, 658, 500), (115, 1010)),
            ((215, 712, 500), (135, 1110)), ((262, 754, 500), (205, 1190)), ((395, 762, 500), (370, 1166)), ((265, 424, 347), (325, 655)), ((250, 424, 394), (262, 645)),
            ((207, 555, 443), (200, 845)), ((570, 405, 222), (780, 627)), ((535, 590, 240), (690, 907)), ((613, 480, 200), (845, 710)), ((532, 520, 255), (695, 770)),
            ((540, 37, 500), (680, 85)), ((876, 330, 500), (1190, 520)), ((755, 680, 500), (890, 1180)), ((455, 860, 500), (420, 1320)), ((780, 840, 500), (893, 1300)),
        ],
        "forward": [(220, 0.0), (340, -0.0015), (424, 0.0), (522, 0.0), (618, 0.0), (658, 0.001), (712, 0.003), (754, 0.003), (850, 0.0)],
    },
    "woman6": {
        "folder": "P03", "skin": "designed_tan", "middle": (0.0339, 1.5590), "scale": 1.65, "eyes": (520, 659), "level": 391,
        "front": [
            ((399, 391), (358, 658), (682, 658)), ((436, 396), (437, 682), (607, 682)), ((357, 386), (290, 665), (750, 665)), ((399, 376), (358, 630), (682, 630)), ((399, 405), (358, 692), (682, 692)),
            ((447, 520), (433, 870), (620, 870)), ((500, 545), (525, 910)), ((500, 400), (525, 670)), ((415, 601), (398, 1033), (655, 1031)), ((500, 611), (526, 1028)),
            ((500, 584), (526, 993)), ((500, 646), (526, 1087)), ((500, 722), (525, 1260)), ((335, 662), (238, 1105), (790, 1110)), ((400, 708), (370, 1220), (680, 1220)),
            ((268, 545), (182, 920), (852, 920)), ((202, 400), (62, 680), (963, 680)), ((218, 375), (92, 630), (935, 630)), ((240, 543), (158, 928), (872, 928)), ((243, 375), (165, 650), (860, 650)),
            ((245, 300), (145, 520), (885, 520)), ((500, 37), (525, 85)), ((335, 790), (245, 1270), (780, 1270), "still"),
        ],
        "side": [
            ((165, 508, 500), (43, 775)), ((202, 545, 500), (108, 830)), ((222, 395, 500), (150, 610)), ((215, 320, 500), (138, 520)), ((235, 205, 500), (165, 400)),
            ((295, 125, 500), (205, 305)), ((196, 586, 500), (101, 895)), ((210, 606, 500), (130, 930)), ((241, 598, 415), (205, 935)), ((204, 632, 500), (113, 955)),
            ((213, 685, 500), (133, 1055)), ((255, 726, 500), (200, 1127)), ((375, 732, 500), (365, 1108)), ((270, 390, 357), (272, 615)), ((250, 391, 399), (225, 610)),
            ((213, 530, 447), (180, 800)), ((542, 371, 218), (710, 591)), ((512, 545, 240), (640, 861)), ((580, 440, 202), (778, 680)), ((505, 480, 255), (645, 745)),
            ((515, 37, 500), (650, 120)), ((835, 310, 500), (1060, 520)), ((724, 640, 500), (858, 1080)), ((445, 850, 500), (430, 1270)), ((755, 810, 500), (880, 1270)),
        ],
        "forward": [(205, 0.0), (320, -0.0015), (391, 0.0), (508, 0.0), (586, 0.0), (632, 0.001), (685, 0.003), (726, 0.003), (830, 0.0)],
    },
}


class Bend:
    """A smooth map of the plane that takes some points exactly to others (thin plate spline)."""

    def __init__(self, a, b, soft=0.0):
        self.a = np.asarray(a, float)
        b = np.asarray(b, float)
        self.unit = np.ptp(self.a, axis=0).max()
        self.a = self.a / self.unit
        n = len(self.a)
        p = np.concatenate([np.ones((n, 1)), self.a], axis=1)
        k = self.kernel(self.a) + np.eye(n) * soft
        m = np.block([[k, p], [p.T, np.zeros((3, 3))]])
        self.w = np.linalg.solve(m, np.concatenate([b, np.zeros((3, b.shape[1]))]))

    def kernel(self, q):
        d = ((q[:, None] - self.a[None]) ** 2).sum(axis=2)
        return d * np.log(np.maximum(d, 1e-12)) * 0.5

    def __call__(self, q):
        q = np.asarray(q, float) / self.unit
        out = []
        for part in np.array_split(q, max(1, len(q) // 100000)):
            out.append(self.kernel(part) @ self.w[:-3] + self.w[-3] + part @ self.w[-2:])
        return np.concatenate(out)


def smoothstep(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Likeness:
    def __init__(self, name):
        self.d = DESIGNS[name]
        self.cy, self.cz = self.d["middle"]
        a, b = [], []
        for one in self.d["front"]:
            (x, y), places = one[0], [p for p in one[1:] if p != "still"]
            goal = np.mean([[(p[0] - self.d["eyes"][0]) * s, p[1] - self.d["eyes"][1]] for p, s in zip(places, (1, -1))], axis=0) / self.d["scale"]
            goal = np.array([500 + goal[0], self.d["level"] + goal[1]])
            if len(places) == 1:
                goal[0] = 500
            if one[-1] == "still":
                goal = np.array([x, y], float)
            a.append((x, y))
            b.append(goal - (x, y))
            if len(places) == 2:
                a.append((1000 - x, y))
                b.append((goal - (x, y)) * (-1, 1))
        self.field = Bend(a, b, 0.002)
        self.a = a

    def front(self, p):
        return np.stack([500 - p[:, 0] / PX, 500 - (p[:, 2] - self.cz) / PX], axis=1)

    def side(self, p):
        return np.stack([500 - (p[:, 1] - self.cy) / PX, 500 - (p[:, 2] - self.cz) / PX], axis=1)

    def shift(self, p):
        """How far each point (m, as the figure stands) moves."""
        at = self.front(p)
        by = self.field(np.stack([at[:, 0], np.clip(at[:, 1], 0, 900)], axis=1))
        low = self.d["front"][-1][0][1]
        fade = 1 - smoothstep(at[:, 1], low - 40, low + 70)
        heights, forward = zip(*self.d["forward"])
        ahead = np.interp(at[:, 1], heights, forward) * smoothstep(self.side(p)[:, 0], 480, 280)
        return np.stack([-by[:, 0] * PX * fade, ahead, -by[:, 1] * PX * fade], axis=1)

    def move(self, p, what):
        by = self.shift(p)
        if what == "Eyes":
            # They stay round.
            for one in (p[:, 0] < 0, p[:, 0] >= 0):
                by[one] = self.shift((p[one].min(axis=0) + p[one].max(axis=0))[None] / 2)
        return p + by

    def wave(self, p):
        """A tail of hair behind the head, fuller and in waves."""
        back = smoothstep(-p[:, 1], 0.070, 0.100)
        tie = p[p[:, 1] < -0.09, 2].max() - 0.02
        down = np.maximum(tie - p[:, 2], 0)
        t = back * smoothstep(down, 0.01, 0.12)
        size = self.d["waves"]
        out = p.copy()
        out[:, 0] += p[:, 0] * 0.45 * t + size * t * np.sin(down * 2 * np.pi / 0.115 + p[:, 1] * 25)
        out[:, 1] += -0.012 * t + size * 0.8 * t * np.cos(down * 2 * np.pi / 0.115 + p[:, 0] * 30)
        return out

    def points(self):
        """Landmarks in both views of the moved head, and in the pictures."""
        a, b = [], []
        for one in self.d["front"]:
            (x, y), places = one[0], [p for p in one[1:] if p != "still"]
            for k, place in enumerate(places):
                a.append(((500 - (x if k == 0 else 1000 - x)) * PX, self.cy + 0.09, self.cz + (500 - y) * PX))
                b.append(place)
        a = np.array(a)
        front = self.front(a + self.shift(a)), np.array(b, float)
        a = np.array([((500 - x) * PX, self.cy + (500 - y) * PX, self.cz + (500 - z) * PX) for (y, z, x), _ in self.d["side"]])
        return front, (self.side(a + self.shift(a)), np.array([p for _, p in self.d["side"]], float))


def load(path):
    image = bpy.data.images.load(path)
    rgb = np.array(image.pixels[:], np.float32).reshape(image.size[1], image.size[0], -1)[::-1, :, :3].copy()
    bpy.data.images.remove(image)
    return rgb


def sample(rgb, at):
    h, w = rgb.shape[:2]
    x, y = np.clip(at[:, 0], 0, w - 1.001), np.clip(at[:, 1], 0, h - 1.001)
    i, j = x.astype(int), y.astype(int)
    u, v = (x - i)[:, None], (y - j)[:, None]
    return (rgb[j, i] * (1 - u) + rgb[j, i + 1] * u) * (1 - v) + (rgb[j + 1, i] * (1 - u) + rgb[j + 1, i + 1] * u) * v


def spread(points, faces, corners, size):
    """Where on the figure each point of the skin's picture lies, and which way it looks there."""
    normals = np.zeros_like(points)
    for f in faces:
        normals[f] += np.cross(points[f[1]] - points[f[0]], points[f[-1]] - points[f[0]])
    normals /= np.maximum(np.linalg.norm(normals, axis=1), 1e-12)[:, None]
    where, look = np.zeros((size, size, 3), np.float32), np.zeros((size, size, 3), np.float32)
    known = np.zeros((size, size), bool)
    for f, uv in zip(faces, corners):
        uv = np.asarray(uv) * size - 0.5
        for k in range(1, len(f) - 1):
            t = uv[[0, k, k + 1]]
            x0, y0 = np.maximum(np.floor(t.min(axis=0)).astype(int) - 1, 0)
            x1, y1 = np.minimum(np.ceil(t.max(axis=0)).astype(int) + 2, size)
            e, g = t[1] - t[0], t[2] - t[0]
            area = e[0] * g[1] - e[1] * g[0]
            if abs(area) < 1e-9 or x1 <= x0 or y1 <= y0:
                continue
            y, x = np.mgrid[y0:y1, x0:x1]
            px, py = x - t[0][0], y - t[0][1]
            b = (px * g[1] - py * g[0]) / area
            c = (e[0] * py - e[1] * px) / area
            slack = 0.8 / max(abs(area) ** 0.5, 0.8)
            inside = (b > -slack) & (c > -slack) & (b + c < 1 + slack)
            exact = (b >= 0) & (c >= 0) & (b + c <= 1)
            put = inside & (exact | ~known[y0:y1, x0:x1])
            if not put.any():
                continue
            share = np.stack([1 - b - c, b, c], axis=2)[put]
            ids = [f[0], f[k], f[k + 1]]
            where[y0:y1, x0:x1][put] = share @ points[ids]
            look[y0:y1, x0:x1][put] = share @ normals[ids]
            known[y0:y1, x0:x1] |= put
    look /= np.maximum(np.linalg.norm(look, axis=2), 1e-9)[..., None]
    return where, look, known


def seen(at, depth):
    """Not behind something else, as an ear is before the neck."""
    cell = np.clip((at / 4).astype(int), 0, 299)
    nearest = np.full((300, 300), -1e9)
    np.maximum.at(nearest, (cell[:, 1], cell[:, 0]), depth)
    return smoothstep(depth - nearest[cell[:, 1], cell[:, 0]], -0.010, -0.005)


def paint(like, base, folder, points, faces, corners, outward):
    """`base` (rows from the bottom, as Blender has them) with the design's face on it."""
    size = base.shape[0]
    where, look, known = spread(points, faces, corners, size)
    look *= outward
    p, n = where[known], look[known]
    under = base[known]
    (fa, fb), (sa, sb) = like.points()
    front, side = load(os.path.join(folder, "head_front.png")), load(os.path.join(folder, "head_left.png"))
    at_front, at_side = like.front(p), like.side(p)
    in_front, in_side = Bend(fa, fb)(at_front), Bend(sa, sb)(at_side)
    first, second = sample(front, in_front), sample(side, in_side)
    grey = np.array([0.3, 0.5, 0.2])

    def there(picture, at):
        """1 on the head, 0 on the grey ground, a little in from its edge."""
        ground = picture[8, 8]
        off = (np.abs(picture - ground).max(axis=2) > 0.10).astype(np.float32)
        for axis in (0, 1):
            total = np.cumsum(np.pad(off, [(9, 8) if a == axis else (0, 0) for a in (0, 1)], mode="edge"), axis=axis)
            off = (np.take(total, range(17, total.shape[axis]), axis=axis) - np.take(total, range(0, total.shape[axis] - 17), axis=axis)) / 17
        return smoothstep(sample(np.repeat(off[..., None], 3, axis=2), at)[:, 0], 0.75, 1.0)

    lit_front = smoothstep(n[:, 1], 0.30, 0.72) * seen(at_front, p[:, 1]) * there(front, in_front)
    ends = smoothstep(at_side[:, 1], 940, 800)
    lit_side = smoothstep(np.abs(n[:, 0]), 0.12, 0.5) * there(side, in_side)
    for one in (p[:, 0] < 0, p[:, 0] >= 0):
        lit_side[one] *= seen(at_side[one], np.abs(p[one, 0]))
    # The same brightness where both see the skin.
    both = (lit_front > 0.3) & (lit_side > 0.3) & (first @ grey > 0.25) & (second @ grey > 0.25)
    second = second * (np.median(first[both], axis=0) / np.median(second[both], axis=0))
    bare = (lit_front > 0.9) & (first @ grey > 0.3)
    tint = np.median(first[bare], axis=0)
    skin = np.median(under[bare], axis=0)
    print("  design's skin", tint.round(3), "ours", skin.round(3), "both", int(both.sum()))
    gain = tint / skin
    whole = base * gain
    # Hair in the old picture keeps its own colour.
    dark = smoothstep(base @ grey, 0.10, 0.26)[..., None]
    whole = np.clip(whole * dark + base * (1 - dark), 0, 1)
    under = whole[known]
    # The eyes of the picture are not skin; what is there are the edges of the lids.
    eyes = np.zeros(len(p))
    marks = [m for m in like.d["front"][:5]]
    for k in (1, 2):
        inner, outer, up, down = (np.array(marks[i][k], float) for i in (1, 2, 3, 4))
        middle, wide = (inner + outer) / 2, abs(inner[0] - outer[0]) / 2
        tall = (down[1] - up[1]) / 2
        q = (in_front - [middle[0], (up[1] + down[1]) / 2]) / [wide * 1.02, tall * 1.05]
        eyes = np.maximum(eyes, 1 - smoothstep((np.abs(q) ** [1.6, 2.0]).sum(axis=1), 0.75, 1.1))
    first = first * (1 - eyes[:, None]) + tint * [0.90, 0.84, 0.82] * eyes[:, None]
    # The picture from the left has an open eye as well; the back of the head lies behind the same place.
    eyes = (eyes * smoothstep(at_side[:, 0], 480, 420))[:, None]
    second = second * (1 - eyes) + tint * [0.90, 0.84, 0.82] * eyes
    a = lit_front * ends
    b = lit_side * ends * (1 - a)
    rest = np.clip(1 - a - b, 0, 1)
    out = whole.copy()
    out[known] = first * a[:, None] + second * b[:, None] + under * rest[:, None]
    return out


def spans(picture):
    """Of trousers laid flat: the rows they fill, the row where the legs part, and both legs' edges by row."""
    ground = picture[8, 8]
    on = np.abs(picture - ground).max(axis=2) > 0.12
    rows = np.nonzero(on.mean(axis=1) > 0.15)[0]
    top, end = rows[0], rows[-1]
    first = np.array([np.nonzero(r)[0][0] if r.any() else 0 for r in on])
    last = np.array([np.nonzero(r)[0][-1] if r.any() else 0 for r in on])
    middle = int(np.median((first + last)[rows]) / 2)
    gap = np.array([not on[r, middle - 6:middle + 7].any() for r in range(len(on))])
    crotch = next(r for r in range(top + (end - top) // 8, end) if gap[r:r + 12].all())
    inner = np.zeros((len(on), 2)) + middle
    for r in range(crotch, end + 1):
        empty = ~on[r]
        a = b = middle
        while a > 0 and empty[a]:
            a -= 1
        while b < on.shape[1] - 1 and empty[b]:
            b += 1
        inner[r] = a, b
    return top, crotch, end, first, last, inner


def filled(picture):
    """Where the thing lies on its light grey ground; its shadow is darker than the ground and does not count."""
    return (picture - picture[8, 8]).max(axis=2) > 0.045


def paint_shoes(base, folder, points, faces, corners, colour):
    """Both shoes with the design's side and top pictures on them. Gives the colour and the height of each point."""
    middle = np.array([np.asarray(c)[:, :2].mean(axis=0) for c in corners])
    shoe = ~((middle[:, 0] > 0.83) & (middle[:, 1] > 0.73))  # the rest are the socks
    faces, corners = [f for f, s in zip(faces, shoe) if s], [c for c, s in zip(corners, shoe) if s]
    where, look, known = spread(points, faces, corners, base.shape[0])
    p, n = where[known], look[known]
    used = points[np.unique([i for f in faces for i in f])]
    aside, above = load(os.path.join(folder, "shoes_side.png")), load(os.path.join(folder, "shoes_top.png"))
    on_side, on_top = filled(aside), filled(above)
    columns = np.nonzero(on_side.mean(axis=0) > 0.02)[0]
    rows = np.nonzero(on_top.mean(axis=1) > 0.05)[0]
    floor = np.nonzero(on_side.mean(axis=1) > 0.2)[0][-1]
    roof = np.array([np.nonzero(c)[0][0] if c.any() else floor - 1 for c in on_side.T], float)
    left = np.array([np.nonzero(r)[0][0] if r.any() else 0 for r in on_top], float)
    right = np.array([np.nonzero(r)[0][-1] if r.any() else 1 for r in on_top], float)
    light = np.ones((len(p), 3))
    for one, own in ((p[:, 0] > 0, used[used[:, 0] > 0]), (p[:, 0] <= 0, used[used[:, 0] <= 0])):
        if not one.any():
            continue
        centre = own[:, :2].mean(axis=0)
        ahead = np.linalg.eigh(np.cov((own[:, :2] - centre).T))[1][:, 1]
        ahead = ahead * np.sign(ahead[1])
        across = np.array([ahead[1], -ahead[0]])
        a, b = (own[:, :2] - centre) @ ahead, (own[:, :2] - centre) @ across
        steps = np.linspace(a.min(), a.max(), 40)
        near = [np.abs(a - s) < 0.014 for s in steps]
        tall = np.array([own[k, 2].max() if k.any() else np.nan for k in near])
        low = np.array([b[k].min() if k.any() else np.nan for k in near])
        high = np.array([b[k].max() if k.any() else np.nan for k in near])
        for line in (tall, low, high):
            good = ~np.isnan(line)
            line[:] = np.interp(steps, steps[good], line[good])
            line[:] = np.convolve(np.pad(line, 4, mode="edge"), np.hanning(11)[1:-1] / np.hanning(11).sum(), mode="valid")
        q = p[one]
        along, over = (q[:, :2] - centre) @ ahead, (q[:, :2] - centre) @ across
        t = np.clip((along - a.min()) / (a.max() - a.min()), 0.015, 0.985)
        h = np.clip((q[:, 2] - own[:, 2].min()) / (np.interp(along, steps, tall) - own[:, 2].min()), 0.02, 0.96)
        x = columns[0] + t * (columns[-1] - columns[0])
        beside = sample(aside, np.stack([x, floor - h * (floor - np.interp(x, np.arange(len(roof)), roof))], axis=1))
        y = rows[-1] - t * (rows[-1] - rows[0])
        w = np.clip((over - np.interp(along, steps, low)) / np.maximum(np.interp(along, steps, high) - np.interp(along, steps, low), 1e-4), 0.03, 0.97)
        l, r = np.interp(y, np.arange(len(left)), left), np.interp(y, np.arange(len(right)), right)
        down = sample(above, np.stack([l + w * (r - l), y], axis=1))
        beside, down = beside / np.median(beside, axis=0), down / np.median(down, axis=0)
        # Which way is out shows at the sides of the shoe.
        away = np.sign(((q[:, :2] - centre) @ across * (n[one][:, :2] @ across)).mean())
        up = smoothstep(n[one][:, 2] * away, 0.50, 0.78)[:, None]
        light[one] = beside * (1 - up) + down * up
    out, height = base.copy(), np.ones(base.shape[:2])
    level = np.clip(light, 0.3, 1.12)
    out[known] = np.array(colour) * level ** 2.2
    height[known] = level.mean(axis=1)
    return out, height


def paint_jeans(base, folder, points, faces, corners):
    """Trousers of the design wrapped round the legs: the front picture round the front half, the other behind."""
    where, _look, known = spread(points, faces, corners, base.shape[0])
    p = where[known]
    used = points[np.unique([i for f in faces for i in f])]
    low, high = used[:, 2].min(), used[:, 2].max()
    parts = used[np.abs(used[:, 0]) < 0.012, 2].min()
    steps = np.linspace(low, high, 60)

    def middles(some):
        """The middle of a tube at each height."""
        out = []
        for z in steps:
            ring = some[np.abs(some[:, 2] - z) < 0.03]
            out.append((ring[:, :2].min(axis=0) + ring[:, :2].max(axis=0)) / 2 if len(ring) > 3 else [np.nan, np.nan])
        out = np.array(out)
        for k in (0, 1):
            good = ~np.isnan(out[:, k])
            out[:, k] = np.interp(steps, steps[good], out[good, k])
        return out
    whole = middles(used)
    legs = [middles(used[(used[:, 0] > 0) & (used[:, 2] < parts + 0.02)]), middles(used[(used[:, 0] <= 0) & (used[:, 2] < parts + 0.02)])]
    blend = smoothstep(p[:, 2], parts - 0.06, parts + 0.05)
    which = np.where(p[:, 0] > 0, 0, 1)

    def round_(tube, q):
        x, y = q[:, 0] - np.interp(q[:, 2], steps, tube[:, 0]), q[:, 1] - np.interp(q[:, 2], steps, tube[:, 1])
        front = np.arctan2(y, x) / np.pi
        return front
    hip = round_(whole, p)
    leg = np.where(which == 0, round_(legs[0], p), round_(legs[1], p))
    on_leg = blend < 0.5
    ahead = np.where(on_leg, leg, hip) >= 0
    out = np.zeros_like(p)
    for behind, name in ((False, "jeans_front.png"), (True, "jeans_back.png")):
        picture = load(os.path.join(folder, name))
        top, crotch, end, first, last, inner = spans(picture)
        take = ahead != behind
        q = p[take]
        z = q[:, 2]
        row = np.where(z > parts, crotch - (z - parts) / (high - parts) * (crotch - top - 3), crotch + (parts - z) / (parts - low) * (end - crotch - 3))
        r = np.clip(row.astype(int), top + 2, end - 2)

        def share(turn):
            # From the picture's left to its right; seen from behind that is the other way round.
            u = np.where(turn < 0, 1 + turn, 1.0) if behind else np.clip(turn, 0, 1)
            return np.clip(u, 0.0, 1.0)
        u_hip, u_leg = share(hip[take]), share(leg[take])
        inset = 7.0
        a, b = first[r] + inset, last[r] - inset
        x_hip = a + (b - a) * u_hip
        left = (which[take] == 0) != behind
        la, lb = np.where(left, a, inner[r, 1] + inset * (r > crotch)), np.where(left, inner[r, 0] - inset * (r > crotch), b)
        x_leg = la + (lb - la) * u_leg
        t = blend[take]
        out[take] = sample(picture, np.stack([x_hip * t + x_leg * (1 - t), row], axis=1))
    done = base.copy()
    done[known] = out
    return done
