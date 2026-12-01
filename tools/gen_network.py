#!/usr/bin/env python3
"""노선 데이터(data/stations.json, data/services.json) 생성기.
1호선 전체(연천~신창·인천·광명·서동탄), 2호선(순환선 + 성수·신정지선, 급행 없음), 9호선(급행 있음).
주행시간·배차는 게임용 근사치. 역마다 map(노선도 좌표, 대략적인 지리 배치)과 line(호선)을 넣는다.
같은 이름의 역(시청·신도림·신설동·노량진·당산·종합운동장)은 호선이 달라도 환승역으로 자동 연결된다.
실행: python3 tools/gen_network.py
"""
import json, os

ROOT = os.path.join(os.path.dirname(__file__), "..")
stations = []   # 순서 유지
by_id = {}
chains = []

def st(sid, name, en, xy, line="1", transfer=None):
    if sid in by_id:
        return
    d = {"id": sid, "name": name, "name_en": en, "line": line, "map": [round(xy[0], 2), round(xy[1], 2)]}
    if transfer:
        d["transfer"] = transfer
    by_id[sid] = d
    stations.append(d)

def chain(cid, row, ids, runs, down_dir, up_dir, loop=False, comment=""):
    c = {"id": cid, "map_row": row, "down_dir": down_dir, "up_dir": up_dir, "stations": ids, "run_sec": runs}
    if loop:
        c["loop"] = True
    if comment:
        c["_comment"] = comment
    chains.append(c)

def line_pts(start, step, n):
    return [(start[0] + step[0] * k, start[1] + step[1] * k) for k in range(n)]

# ── 1호선 ─────────────────────────────────────────────
# 경원선(연천~청량리)·서울 지하 구간(청량리~서울역): 하행 = 서울 방향
north = [
    ("yeoncheon", "연천", "Yeoncheon"), ("jeongok", "전곡", "Jeongok"), ("cheongsan", "청산", "Cheongsan"),
    ("soyosan", "소요산", "Soyosan"), ("dongducheon", "동두천", "Dongducheon"), ("bosan", "보산", "Bosan"),
    ("dongducheon_jungang", "동두천중앙", "Dongducheon Jungang"), ("jihaeng", "지행", "Jihaeng"),
    ("deokjeong", "덕정", "Deokjeong"), ("deokgye", "덕계", "Deokgye"), ("yangju", "양주", "Yangju"),
    ("nogyang", "녹양", "Nogyang"), ("ganeung", "가능", "Ganeung"), ("uijeongbu", "의정부", "Uijeongbu"),
    ("hoeryong", "회룡", "Hoeryong"), ("mangwolsa", "망월사", "Mangwolsa"), ("dobongsan", "도봉산", "Dobongsan"),
    ("dobong", "도봉", "Dobong"), ("banghak", "방학", "Banghak"), ("changdong", "창동", "Changdong"),
    ("nokcheon", "녹천", "Nokcheon"), ("wolgye", "월계", "Wolgye"), ("kwangwoon", "광운대", "Kwangwoon Univ."),
    ("seokgye", "석계", "Seokgye"), ("sinimun", "신이문", "Sinimun"), ("hufs", "외대앞", "Hankuk Univ. of Foreign Studies"),
    ("hoegi", "회기", "Hoegi"), ("cheongnyangni", "청량리", "Cheongnyangni"), ("jegi", "제기동", "Jegi-dong"),
    ("sinseol", "신설동", "Sinseol-dong"), ("dongmyo", "동묘앞", "Dongmyo"), ("dongdaemun", "동대문", "Dongdaemun"),
    ("jongno5", "종로5가", "Jongno 5(o)-ga"), ("jongno3", "종로3가", "Jongno 3(sam)-ga"), ("jonggak", "종각", "Jonggak"),
    ("cityhall", "시청", "City Hall"),
]
north_tf = {"soyosan": None, "uijeongbu": ["의정부경전철"], "dobongsan": ["7호선"], "changdong": ["4호선"],
            "seokgye": ["6호선"], "hoegi": ["경의·중앙선"], "cheongnyangni": ["경의·중앙선", "수인·분당선"],
            "sinseol": ["2호선", "우이신설선"], "dongmyo": ["6호선"], "dongdaemun": ["4호선"], "jongno3": ["3호선", "5호선"],
            "cityhall": ["2호선"]}
# 노선도 좌표: 연천(위)에서 내려와 청량리에서 서쪽으로 꺾여 시청까지
nxy = {}
y = -27.0
for k, (sid, _, _) in enumerate(north[:27]):   # 연천 ~ 회기
    nxy[sid] = (8.0, y)
    y += 0.55 if k < 13 else 1.25
nxy["cheongnyangni"] = (8.0, -1.0)
for k, sid in enumerate(["jegi", "sinseol", "dongmyo", "dongdaemun", "jongno5", "jongno3", "jonggak", "cityhall"]):
    nxy[sid] = (7.0 - k, 0.0 if k else -0.5)
for sid, name, en in north:
    st(sid, name, en, nxy[sid], "1", north_tf.get(sid))
north_runs = [300, 240, 240] + [150] * 10 + [120] * 14 + [120, 90, 90, 90, 90, 90, 90, 90, 90]
chain("gyeongwon", 0, [s[0] for s in north], north_runs[:len(north) - 1], "서울·인천·천안", "의정부·소요산",
      comment="경원선(연천~청량리)과 서울 지하 구간(청량리~시청)")

# 시청~구로 (서울역 포함)
trunk = [("cityhall", None, None), ("seoul", "서울역", "Seoul Station"), ("namyeong", "남영", "Namyeong"),
         ("yongsan", "용산", "Yongsan"), ("noryangjin", "노량진", "Noryangjin"), ("daebang", "대방", "Daebang"),
         ("singil", "신길", "Singil"), ("yeongdeungpo", "영등포", "Yeongdeungpo"), ("sindorim", "신도림", "Sindorim"),
         ("guro", "구로", "Guro")]
txy = {"seoul": (0.0, 1.2), "namyeong": (0.0, 2.2), "yongsan": (0.0, 3.2), "noryangjin": (-0.5, 4.0),
       "daebang": (-1.0, 4.6), "singil": (-1.5, 5.1), "yeongdeungpo": (-2.1, 5.6), "sindorim": (-3.0, 6.0), "guro": (-3.6, 6.6)}
ttf = {"seoul": ["4호선", "경의·중앙선", "공항철도", "GTX-A"], "yongsan": ["경의·중앙선"], "noryangjin": ["9호선"],
       "daebang": ["신림선"], "singil": ["5호선"], "sindorim": ["2호선"]}
for sid, name, en in trunk[1:]:
    st(sid, name, en, txy[sid], "1", ttf.get(sid))
chain("trunk", 1, [s[0] for s in trunk], [90, 120, 90, 180, 120, 90, 90, 90, 120], "인천·천안", "서울·청량리",
      comment="시청~구로 (서울역에서 구로까지는 경인·경부선 공용)")

gyeongin = [("guro", None, None), ("guil", "구일", "Guil"), ("gaebong", "개봉", "Gaebong"), ("oryu_dong", "오류동", "Oryu-dong"),
            ("onsu", "온수", "Onsu"), ("yeokgok", "역곡", "Yeokgok"), ("sosa", "소사", "Sosa"), ("bucheon", "부천", "Bucheon"),
            ("jung_dong", "중동", "Jung-dong"), ("songnae", "송내", "Songnae"), ("bugae", "부개", "Bugae"),
            ("bupyeong", "부평", "Bupyeong"), ("baegun", "백운", "Baegun"), ("dongam", "동암", "Dongam"),
            ("ganseok", "간석", "Ganseok"), ("juan", "주안", "Juan"), ("dohwa", "도화", "Dohwa"), ("jemulpo", "제물포", "Jemulpo"),
            ("dowon", "도원", "Dowon"), ("dongincheon", "동인천", "Dongincheon"), ("incheon", "인천", "Incheon")]
gtf = {"onsu": ["7호선"], "sosa": ["서해선"], "bupyeong": ["인천1호선"], "juan": ["인천2호선"], "incheon": ["수인·분당선"]}
for k, (sid, name, en) in enumerate(gyeongin[1:], start=1):
    st(sid, name, en, (-3.6 - 0.9 * k, 6.6 + (0.25 if k % 2 else 0.0) * 0), "1", gtf.get(sid))
chain("gyeongin", 2, [s[0] for s in gyeongin],
      [120, 120, 120, 120, 150, 120, 120, 120, 120, 120, 120, 120, 90, 120, 90, 90, 90, 120, 90, 120], "인천", "서울")

gyeongbu = [("guro", None, None), ("gasan", "가산디지털단지", "Gasan Digital Complex"), ("doksan", "독산", "Doksan"),
            ("geumcheon", "금천구청", "Geumcheon-gu Office"), ("seoksu", "석수", "Seoksu"), ("gwanak", "관악", "Gwanak"),
            ("anyang", "안양", "Anyang"), ("myeonghak", "명학", "Myeonghak"), ("geumjeong", "금정", "Geumjeong"),
            ("gunpo", "군포", "Gunpo"), ("dangjeong", "당정", "Dangjeong"), ("uiwang", "의왕", "Uiwang"),
            ("skku", "성균관대", "Sungkyunkwan Univ."), ("hwaseo", "화서", "Hwaseo"), ("suwon", "수원", "Suwon"),
            ("seryu", "세류", "Seryu"), ("byeongjeom", "병점", "Byeongjeom"), ("sema", "세마", "Sema"),
            ("osan_univ", "오산대", "Osan College"), ("osan", "오산", "Osan"), ("jinwi", "진위", "Jinwi"),
            ("songtan", "송탄", "Songtan"), ("seojeongri", "서정리", "Seojeong-ri"), ("pyeongtaek_jije", "평택지제", "Pyeongtaek Jije"),
            ("pyeongtaek", "평택", "Pyeongtaek"), ("seonghwan", "성환", "Seonghwan"), ("jiksan", "직산", "Jiksan"),
            ("dujeong", "두정", "Dujeong"), ("cheonan", "천안", "Cheonan"), ("bongmyeong", "봉명", "Bongmyeong"),
            ("ssangyong", "쌍용", "Ssangyong"), ("asan", "아산", "Asan"), ("tangjeong", "탕정", "Tangjeong"),
            ("baebang", "배방", "Baebang"), ("onyang", "온양온천", "Onyang Oncheon"), ("sinchang", "신창", "Sinchang")]
btf = {"gasan": ["7호선"], "geumjeong": ["4호선"], "suwon": ["수인·분당선"], "pyeongtaek_jije": ["SRT"], "cheonan": ["KTX"]}
for k, (sid, name, en) in enumerate(gyeongbu[1:], start=1):
    st(sid, name, en, (-3.0, 6.6 + 0.85 * k if k <= 14 else 6.6 + 0.85 * 14 + 0.6 * (k - 14)), "1", btf.get(sid))
chain("gyeongbu", 3, [s[0] for s in gyeongbu],
      [150, 90, 120, 180, 120, 120, 120, 120, 120, 90, 150, 150, 180, 120,
       120, 180, 120, 120, 120, 150, 150, 120, 120, 150, 180, 180, 150, 120, 150, 120, 150, 150, 120, 150, 150],
      "천안·신창", "서울")
st("gwangmyeong", "광명", "Gwangmyeong", (-4.3, 9.9), "1", ["KTX"])
chain("gwangmyeong_shuttle", 4, ["geumcheon", "gwangmyeong"], [300], "광명", "영등포")
st("seodongtan", "서동탄", "Seodongtan", (-1.8, 19.8), "1")
chain("seodongtan_branch", 4, ["byeongjeom", "seodongtan"], [210], "서동탄", "서울")

# ── 2호선 (외선순환 = 시계 방향 = 하행) ─────────────────
L2 = [
    ("cityhall", "시청", "City Hall", (0.25, 0.25)), ("euljiro1", "을지로입구", "Euljiro 1(il)-ga", (1.0, 0.5)),
    ("euljiro3", "을지로3가", "Euljiro 3(sam)-ga", (2.0, 0.55)), ("euljiro4", "을지로4가", "Euljiro 4(sa)-ga", (3.0, 0.6)),
    ("ddp", "동대문역사문화공원", "Dongdaemun History & Culture Park", (4.0, 0.65)), ("sindang", "신당", "Sindang", (5.0, 0.9)),
    ("sangwangsimni", "상왕십리", "Sangwangsimni", (5.9, 1.2)), ("wangsimni", "왕십리", "Wangsimni", (6.7, 1.5)),
    ("hanyang", "한양대", "Hanyang Univ.", (7.2, 2.1)), ("ttukseom", "뚝섬", "Ttukseom", (7.7, 2.7)),
    ("seongsu", "성수", "Seongsu", (8.3, 3.2)), ("konkuk", "건대입구", "Konkuk Univ.", (9.2, 3.5)),
    ("guui", "구의", "Guui", (10.1, 3.8)), ("gangbyeon", "강변", "Gangbyeon", (11.0, 4.1)),
    ("jamsilnaru", "잠실나루", "Jamsillaru", (11.4, 4.9)), ("jamsil", "잠실", "Jamsil", (11.0, 5.7)),
    ("jamsilsaenae", "잠실새내", "Jamsilsaenae", (10.1, 6.0)), ("sports", "종합운동장", "Sports Complex", (9.2, 6.2)),
    ("samseong", "삼성", "Samseong", (8.3, 6.5)), ("seolleung", "선릉", "Seolleung", (7.4, 6.8)),
    ("yeoksam", "역삼", "Yeoksam", (6.5, 7.0)), ("gangnam", "강남", "Gangnam", (5.6, 7.2)),
    ("kyodae", "교대", "Seoul Nat'l Univ. of Education", (4.6, 7.3)), ("seocho", "서초", "Seocho", (3.7, 7.4)),
    ("bangbae", "방배", "Bangbae", (2.8, 7.6)), ("sadang", "사당", "Sadang", (1.9, 7.9)),
    ("nakseongdae", "낙성대", "Nakseongdae", (1.0, 8.3)), ("snu", "서울대입구", "Seoul Nat'l Univ.", (0.1, 8.5)),
    ("bongcheon", "봉천", "Bongcheon", (-0.8, 8.5)), ("sillim", "신림", "Sillim", (-1.6, 8.3)),
    ("sindaebang", "신대방", "Sindaebang", (-2.3, 8.0)), ("guro_digital", "구로디지털단지", "Guro Digital Complex", (-2.6, 7.4)),
    ("daerim", "대림", "Daerim", (-2.8, 6.8)), ("sindorim", "신도림", "Sindorim", (-3.2, 6.2)),
    ("mullae", "문래", "Mullae", (-2.9, 5.6)), ("ydp_gucheong", "영등포구청", "Yeongdeungpo-gu Office", (-2.8, 5.0)),
    ("dangsan", "당산", "Dangsan", (-2.6, 4.4)), ("hapjeong", "합정", "Hapjeong", (-2.4, 3.6)),
    ("hongdae", "홍대입구", "Hongik Univ.", (-2.1, 2.8)), ("sinchon", "신촌", "Sinchon", (-1.7, 2.1)),
    ("ewha", "이대", "Ewha Womans Univ.", (-1.3, 1.5)), ("ahyeon", "아현", "Ahyeon", (-0.9, 1.0)),
    ("chungjeongno", "충정로", "Chungjeongno", (-0.4, 0.5)),
]
l2tf = {"cityhall": ["1호선"], "euljiro3": ["3호선"], "euljiro4": ["5호선"], "ddp": ["4호선", "5호선"],
        "sindang": ["6호선"], "wangsimni": ["5호선", "경의·중앙선", "수인·분당선"], "konkuk": ["7호선"], "jamsil": ["8호선"],
        "sports": ["9호선"], "seolleung": ["수인·분당선"], "gangnam": ["신분당선"], "kyodae": ["3호선"], "sadang": ["4호선"],
        "sillim": ["신림선"], "daerim": ["7호선"], "sindorim": ["1호선"], "ydp_gucheong": ["5호선"], "dangsan": ["9호선"],
        "hapjeong": ["6호선"], "hongdae": ["경의·중앙선", "공항철도"], "chungjeongno": ["5호선"]}
for sid, name, en, xy in L2:
    st("l2_" + sid, name, en, xy, "2", l2tf.get(sid))
runs2 = [90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 120, 90, 90, 120, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90,
         90, 90, 90, 90, 90, 90, 90, 90, 90, 120, 90, 90, 90, 90, 90, 90]
chain("line2", 5, ["l2_" + s[0] for s in L2], runs2, "외선순환", "내선순환", loop=True,
      comment="2호선 순환선: 하행=외선순환(시계 방향). loop=true면 마지막 역과 첫 역이 이어진다(run_sec 개수=역 개수)")
for sid, name, en, xy in [("yongdap", "용답", "Yongdap", (8.9, 2.4)), ("sindap", "신답", "Sindap", (8.4, 1.5)),
                          ("yongdu", "용두", "Yongdu", (7.4, 0.8)), ("sinseol", "신설동", "Sinseol-dong", (6.15, 0.3))]:
    st("l2_" + sid, name, en, xy, "2", ["1호선", "우이신설선"] if sid == "sinseol" else None)
chain("line2_seongsu", 6, ["l2_seongsu", "l2_yongdap", "l2_sindap", "l2_yongdu", "l2_sinseol"], [120, 120, 120, 120], "신설동", "성수")
for sid, name, en, xy in [("dorimcheon", "도림천", "Dorimcheon", (-3.9, 5.8)), ("yangcheon_gu", "양천구청", "Yangcheon-gu Office", (-4.7, 5.5)),
                          ("sinjeong_ne", "신정네거리", "Sinjeongnegeori", (-5.5, 5.3)), ("kkachisan", "까치산", "Kkachisan", (-6.3, 5.1))]:
    st("l2_" + sid, name, en, xy, "2", ["5호선"] if sid == "kkachisan" else None)
chain("line2_sinjeong", 6, ["l2_sindorim", "l2_dorimcheon", "l2_yangcheon_gu", "l2_sinjeong_ne", "l2_kkachisan"], [120, 120, 120, 120], "까치산", "신도림")

# ── 9호선 (하행 = 중앙보훈병원 방향) ─────────────────────
L9 = [
    ("gaehwa", "개화", "Gaehwa", (-12.0, 3.0)), ("gimpo_airport", "김포공항", "Gimpo Int'l Airport", (-11.1, 3.2)),
    ("airport_market", "공항시장", "Airport Market", (-10.2, 3.4)), ("sinbanghwa", "신방화", "Sinbanghwa", (-9.4, 3.6)),
    ("magoknaru", "마곡나루", "Magongnaru", (-8.6, 3.8)), ("yangcheon_hyanggyo", "양천향교", "Yangcheon Hyanggyo", (-7.8, 3.95)),
    ("gayang", "가양", "Gayang", (-7.0, 4.05)), ("jeungmi", "증미", "Jeungmi", (-6.2, 4.15)),
    ("deungchon", "등촌", "Deungchon", (-5.4, 4.25)), ("yeomchang", "염창", "Yeomchang", (-4.6, 4.3)),
    ("sinmokdong", "신목동", "Sinmok-dong", (-3.8, 4.35)), ("seonyudo", "선유도", "Seonyudo", (-3.1, 4.4)),
    ("dangsan", "당산", "Dangsan", (-2.45, 4.6)), ("assembly", "국회의사당", "National Assembly", (-1.9, 4.65)),
    ("yeouido", "여의도", "Yeouido", (-1.4, 4.75)), ("saetgang", "샛강", "Saetgang", (-0.9, 4.5)),
    ("noryangjin", "노량진", "Noryangjin", (-0.35, 4.2)), ("nodeul", "노들", "Nodeul", (0.5, 4.5)),
    ("heukseok", "흑석", "Heukseok", (1.3, 4.9)), ("dongjak", "동작", "Dongjak", (2.0, 5.25)),
    ("gubanpo", "구반포", "Gubanpo", (2.7, 5.55)), ("sinbanpo", "신반포", "Sinbanpo", (3.3, 5.85)),
    ("express_bus", "고속터미널", "Express Bus Terminal", (4.0, 6.1)), ("sapyeong", "사평", "Sapyeong", (4.6, 6.3)),
    ("sinnonhyeon", "신논현", "Sinnonhyeon", (5.3, 6.45)), ("eonju", "언주", "Eonju", (6.0, 6.35)),
    ("seonjeongneung", "선정릉", "Seonjeongneung", (6.8, 6.2)), ("samseong_jungang", "삼성중앙", "Samseong Jungang", (7.6, 6.05)),
    ("bongeunsa", "봉은사", "Bongeunsa", (8.4, 6.05)), ("sports", "종합운동장", "Sports Complex", (9.35, 6.4)),
    ("samjeon", "삼전", "Samjeon", (10.0, 6.7)), ("seokchon_gobun", "석촌고분", "Seokchon Gobun", (10.6, 7.0)),
    ("seokchon", "석촌", "Seokchon", (11.2, 7.25)), ("songpanaru", "송파나루", "Songpanaru", (11.8, 7.5)),
    ("hanseong_baekje", "한성백제", "Hanseong Baekje", (12.4, 7.75)), ("olympic_park", "올림픽공원", "Olympic Park", (13.0, 7.6)),
    ("dunchon_oryun", "둔촌오륜", "Dunchon Oryun", (13.6, 7.4)), ("vhs", "중앙보훈병원", "VHS Medical Center", (14.2, 7.2)),
]
l9tf = {"gimpo_airport": ["5호선", "공항철도", "김포골드라인", "서해선"], "magoknaru": ["공항철도"], "dangsan": ["2호선"],
        "yeouido": ["5호선"], "noryangjin": ["1호선"], "dongjak": ["4호선"], "express_bus": ["3호선", "7호선"],
        "sinnonhyeon": ["신분당선"], "seonjeongneung": ["수인·분당선"], "sports": ["2호선"], "seokchon": ["8호선"],
        "olympic_park": ["5호선"]}
for sid, name, en, xy in L9:
    st("l9_" + sid, name, en, xy, "9", l9tf.get(sid))
runs9 = [120, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90,
         90, 90, 90, 90, 90, 90, 90, 90, 90]
chain("line9", 7, ["l9_" + s[0] for s in L9], runs9, "중앙보훈병원", "개화·김포공항")

# ── 운행계통 ──────────────────────────────────────────
services = [
    # 1호선
    {"id": "L_INCHEON", "kind": "local", "route": ["kwangwoon", "seoul", "guro", "incheon"], "stops": "all",
     "down_labels": ["인천"], "up_labels": ["광운대", "청량리"], "first": "05:30", "last": "23:30", "headway_min": 10,
     "down_offset_min": 0, "up_offset_min": 4, "dwell_sec": 30},
    {"id": "L_CHEONAN", "kind": "local", "route": ["dongducheon", "seoul", "guro", "cheonan"], "stops": "all",
     "down_labels": ["천안"], "up_labels": ["동두천"], "first": "05:35", "last": "23:35", "headway_min": 20,
     "down_offset_min": 5, "up_offset_min": 8, "dwell_sec": 30},
    {"id": "L_SINCHANG", "kind": "local", "route": ["soyosan", "seoul", "guro", "sinchang"], "stops": "all",
     "down_labels": ["신창"], "up_labels": ["소요산"], "first": "05:40", "last": "23:00", "headway_min": 30,
     "down_offset_min": 15, "up_offset_min": 18, "dwell_sec": 30},
    {"id": "L_BYEONGJEOM", "kind": "local", "route": ["uijeongbu", "seoul", "guro", "byeongjeom"], "stops": "all",
     "down_labels": ["병점"], "up_labels": ["의정부"], "first": "05:45", "last": "23:20", "headway_min": 20,
     "down_offset_min": 10, "up_offset_min": 13, "dwell_sec": 30},
    {"id": "L_SEODONGTAN", "kind": "local", "route": ["kwangwoon", "seoul", "guro", "byeongjeom", "seodongtan"], "stops": "all",
     "down_labels": ["서동탄"], "up_labels": ["광운대"], "first": "06:00", "last": "22:30", "headway_min": 40,
     "down_offset_min": 25, "up_offset_min": 28, "dwell_sec": 30},
    {"id": "S_YEONCHEON", "kind": "shuttle", "route": ["yeoncheon", "soyosan"], "stops": "all",
     "down_labels": ["소요산"], "up_labels": ["연천"], "first": "05:50", "last": "22:50", "headway_min": 40,
     "down_offset_min": 0, "up_offset_min": 20, "dwell_sec": 30},
    {"id": "E_DONGINCHEON", "kind": "express", "route": ["yongsan", "guro", "dongincheon"],
     "stops": ["yongsan", "noryangjin", "yeongdeungpo", "sindorim", "guro", "gaebong", "yeokgok", "sosa", "bucheon", "songnae",
               "bupyeong", "dongam", "juan", "jemulpo", "dongincheon"],
     "down_labels": ["동인천"], "up_labels": ["용산"], "first": "05:45", "last": "23:00", "headway_min": 15,
     "down_offset_min": 7, "up_offset_min": 2, "dwell_sec": 30, "run_factor": 0.78},
    {"id": "E_CHEONAN", "kind": "express", "route": ["seoul", "guro", "cheonan"],
     "stops": ["seoul", "yongsan", "noryangjin", "yeongdeungpo", "geumcheon", "anyang", "geumjeong", "gunpo", "uiwang", "skku",
               "suwon", "byeongjeom", "osan", "pyeongtaek_jije", "pyeongtaek", "seonghwan", "dujeong", "cheonan"],
     "down_labels": ["천안"], "up_labels": ["서울역"], "first": "05:50", "last": "22:50", "headway_min": 30,
     "down_offset_min": 12, "up_offset_min": 20, "dwell_sec": 30, "run_factor": 0.78},
    {"id": "E_UIJEONGBU", "kind": "express", "route": ["dongducheon", "cheongnyangni", "seoul"],
     "stops": ["dongducheon", "deokjeong", "yangju", "uijeongbu", "dobongsan", "changdong", "kwangwoon", "seokgye", "hoegi",
               "cheongnyangni", "dongmyo", "jongno3", "cityhall", "seoul"],
     "down_labels": ["서울역"], "up_labels": ["동두천"], "first": "06:00", "last": "22:00", "headway_min": 30,
     "down_offset_min": 3, "up_offset_min": 17, "dwell_sec": 30, "run_factor": 0.78},
    {"id": "S_GWANGMYEONG", "kind": "shuttle", "route": ["yeongdeungpo", "guro", "geumcheon", "gwangmyeong"], "stops": "all",
     "down_labels": ["광명"], "up_labels": ["영등포"], "first": "06:10", "last": "22:10", "headway_min": 40,
     "down_offset_min": 0, "up_offset_min": 20, "dwell_sec": 30},
    # 2호선: 급행 없음, 아주 자주 (대신 늘 미어터진다)
    # 2호선 순환 4계통은 아래 LOOP_SERVICES에서 만든다 (출발 시각을 맞춰 어느 역에서든 4분 간격)
    {"id": "L2_SEONGSU", "kind": "local", "line": "2", "route": ["l2_seongsu", "l2_sinseol"], "stops": "all",
     "down_labels": ["신설동"], "up_labels": ["성수"], "first": "05:30", "last": "23:50", "headway_min": 10,
     "down_offset_min": 0, "up_offset_min": 5, "dwell_sec": 30},
    {"id": "L2_SINJEONG", "kind": "local", "line": "2", "route": ["l2_sindorim", "l2_kkachisan"], "stops": "all",
     "down_labels": ["까치산"], "up_labels": ["신도림"], "first": "05:30", "last": "23:50", "headway_min": 10,
     "down_offset_min": 3, "up_offset_min": 8, "dwell_sec": 30},
    # 9호선: 일반 + 급행 (급행 정차역은 플레이마다 바뀐다)
    {"id": "L9_LOCAL", "kind": "local", "line": "9", "route": ["l9_gaehwa", "l9_vhs"], "stops": "all",
     "down_labels": ["중앙보훈병원"], "up_labels": ["개화"], "first": "05:30", "last": "23:40", "headway_min": 8,
     "down_offset_min": 0, "up_offset_min": 3, "dwell_sec": 30},
    {"id": "E9_EXPRESS", "kind": "express", "line": "9", "route": ["l9_gimpo_airport", "l9_vhs"],
     "stops": ["l9_gimpo_airport", "l9_magoknaru", "l9_gayang", "l9_yeomchang", "l9_dangsan", "l9_yeouido", "l9_noryangjin",
               "l9_dongjak", "l9_express_bus", "l9_sinnonhyeon", "l9_seonjeongneung", "l9_bongeunsa", "l9_sports",
               "l9_seokchon", "l9_olympic_park", "l9_vhs"],
     "down_labels": ["중앙보훈병원"], "up_labels": ["김포공항"], "first": "05:40", "last": "23:00", "headway_min": 8,
     "down_offset_min": 4, "up_offset_min": 7, "dwell_sec": 30, "run_factor": 0.74},
]

# ── 2호선 순환 4계통 ─────────────────────────────────
# 출발역이 다른 4계통(시청·성수·강남·신도림)이 섞여 달린다. 한 계통은 한 바퀴 돌면 출발역 바로 앞에서 끝나므로
# 어느 역·어느 방향이든 대부분의 열차를 탈 수 있다. 출발 시각(offset)은 어느 역에서든 도착 간격이 고르게 되도록 계산한다.
loop_ids = ["l2_" + x[0] for x in L2]
DWELL = 30
HEAD = 16 * 60
cum = [0]
for k in range(len(loop_ids)):
    cum.append(cum[-1] + runs2[k] + DWELL)
LAP = cum[-1]
def loop_route(start_idx):
    n = len(loop_ids)
    idx = [(start_idx + j) % n for j in (0, 10, 21, 32)] + [(start_idx - 1) % n]
    return [loop_ids[i] for i in idx]
LOOP_SERVICES = []
for k, start in enumerate([0, 10, 21, 33]):
    # 하행(외선): start에서 출발해 시계 방향. 시청(0번)에 닿는 위상을 k×4분으로 맞춘다
    to_city_down = (LAP - cum[start]) % LAP
    down_off = (k * 240 - to_city_down) % HEAD
    # 상행(내선): (start-1)에서 출발해 반시계 방향. 시청까지 거리 = cum[start-1] (start-1 → 0 반시계)
    end_idx = (start - 1) % len(loop_ids)
    to_city_up = cum[end_idx] % LAP
    up_off = (k * 240 + 120 - to_city_up) % HEAD
    LOOP_SERVICES.append({"id": "L2_LOOP_" + "ABCD"[k], "kind": "local", "line": "2", "loop": True,
        "route": loop_route(start), "stops": "all", "down_labels": ["외선순환"], "up_labels": ["내선순환"],
        "first": "05:30", "last": "23:50", "headway_min": 16,
        "down_offset_min": round(down_off / 60.0, 2), "up_offset_min": round(up_off / 60.0, 2), "dwell_sec": DWELL})
services[10:10] = LOOP_SERVICES

st_comment = ("역 목록과 구간(chain). tools/gen_network.py로 생성한다. line: 호선, map: 노선도 좌표(대략적인 지리 배치). "
              "chain의 stations는 '하행' 순서, run_sec[i]는 stations[i] → stations[i+1] 표준 주행시간(초). "
              "loop=true인 chain(2호선)은 마지막 역 → 첫 역도 이어진다. 이름이 같은 역은 호선이 달라도 환승역으로 연결된다.")
sv_comment = ("운행계통. route는 하행 방향 경유지 목록이며 사이 역은 자동으로 채워진다. stops는 \"all\" 또는 정차역 id 배열 "
              "(급행 정차역은 플레이마다 무작위로 바뀐다). 시간·간격은 게임용 근사치.")
with open(os.path.join(ROOT, "data/stations.json"), "w", encoding="utf-8") as f:
    json.dump({"_comment": st_comment, "stations": stations, "chains": chains}, f, ensure_ascii=False, indent=1)
with open(os.path.join(ROOT, "data/services.json"), "w", encoding="utf-8") as f:
    json.dump({"_comment": sv_comment, "services": services}, f, ensure_ascii=False, indent=1)
for c in chains:
    n = len(c["stations"]) - (0 if c.get("loop") else 1)
    assert len(c["run_sec"]) == n, (c["id"], len(c["run_sec"]), n)
print(len(stations), "stations,", len(chains), "chains,", len(services), "services")
