#!/usr/bin/env python3
"""노선 데이터(data/stations.json, data/services.json) 생성기.
1호선 전체(연천~신창·인천·광명·서동탄), 2호선(순환선 + 성수·신정지선, 급행 없음), 3~8호선(4호선은 급행 있음), 9호선(급행 있음).
주행시간·배차는 게임용 근사치. 역마다 map(노선도 좌표, 대략적인 지리 배치)과 line(호선)을 넣는다.
같은 이름의 역(시청·신도림·종로3가·고속터미널 등)은 호선이 달라도 환승역으로 자동 연결된다.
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

# ── 3·4·5·6·7·8호선 ──────────────────────────────────
# 역 좌표: 대략적인 실제 위경도를 노선도 좌표로 옮긴 뒤(기존 1·2·9호선 역에 맞춘 1차 변환 + 가까운 기존 역 기준 보정),
# 이미 있는 이름의 역(환승역)은 그 자리에 그대로 붙인다. 위경도를 적지 않은 역은 앞뒤 역 사이에 고르게 놓는다.
ANCHOR_GEO = {
    "cityhall": (37.5657, 126.9769), "seoul": (37.5547, 126.9707), "yongsan": (37.5299, 126.9648),
    "noryangjin": (37.5142, 126.9424), "singil": (37.5170, 126.9179), "yeongdeungpo": (37.5156, 126.9073),
    "sindorim": (37.5088, 126.8913), "guro": (37.5030, 126.8819), "gasan": (37.4815, 126.8826),
    "geumjeong": (37.3722, 126.9434), "anyang": (37.4016, 126.9228), "onsu": (37.4922, 126.8233),
    "gaebong": (37.4946, 126.8582), "bucheon": (37.4840, 126.7827), "songnae": (37.4876, 126.7536),
    "bupyeong": (37.4895, 126.7246), "jongno3": (37.5704, 126.9921), "dongdaemun": (37.5714, 127.0098),
    "dongmyo": (37.5732, 127.0165), "sinseol": (37.5753, 127.0251), "cheongnyangni": (37.5801, 127.0469),
    "hoegi": (37.5896, 127.0579), "seokgye": (37.6150, 127.0656), "changdong": (37.6532, 127.0477),
    "dobongsan": (37.6896, 127.0447),
    "l2_euljiro3": (37.5663, 126.9910), "l2_euljiro4": (37.5667, 126.9978), "l2_ddp": (37.5652, 127.0079),
    "l2_sindang": (37.5657, 127.0175), "l2_wangsimni": (37.5612, 127.0371), "l2_seongsu": (37.5446, 127.0559),
    "l2_konkuk": (37.5404, 127.0702), "l2_gangbyeon": (37.5352, 127.0947), "l2_jamsil": (37.5133, 127.1001),
    "l2_sports": (37.5110, 127.0736), "l2_samseong": (37.5088, 127.0631), "l2_gangnam": (37.4979, 127.0276),
    "l2_kyodae": (37.4934, 127.0146), "l2_sadang": (37.4766, 126.9816), "l2_snu": (37.4812, 126.9527),
    "l2_sillim": (37.4842, 126.9297), "l2_daerim": (37.4925, 126.8949), "l2_guro_digital": (37.4852, 126.9015),
    "l2_ydp_gucheong": (37.5257, 126.8960), "l2_dangsan": (37.5343, 126.9025), "l2_hapjeong": (37.5496, 126.9139),
    "l2_hongdae": (37.5571, 126.9245), "l2_sinchon": (37.5552, 126.9369), "l2_chungjeongno": (37.5599, 126.9636),
    "l2_kkachisan": (37.5317, 126.8466),
    "l9_gimpo_airport": (37.5622, 126.8013), "l9_magoknaru": (37.5668, 126.8272), "l9_gayang": (37.5614, 126.8544),
    "l9_yeouido": (37.5216, 126.9243), "l9_dongjak": (37.5028, 126.9796), "l9_express_bus": (37.5049, 127.0049),
    "l9_sinnonhyeon": (37.5046, 127.0250), "l9_seokchon": (37.5055, 127.1069), "l9_olympic_park": (37.5162, 127.1309),
    "l9_vhs": (37.5281, 127.1484),
}

def _fit_affine():
    # 최소제곱: [x, y] = A · [lon, lat, 1]
    rows = [(ANCHOR_GEO[s][1], ANCHOR_GEO[s][0], 1.0, by_id[s]["map"]) for s in ANCHOR_GEO]
    def solve(col):
        import itertools
        m = [[0.0] * 3 for _ in range(3)]
        v = [0.0] * 3
        for lo, la, one, xy in rows:
            f = (lo, la, one)
            for i in range(3):
                v[i] += f[i] * xy[col]
                for j in range(3):
                    m[i][j] += f[i] * f[j]
        # 가우스 소거
        for i in range(3):
            p = max(range(i, 3), key=lambda r: abs(m[r][i]))
            m[i], m[p] = m[p], m[i]
            v[i], v[p] = v[p], v[i]
            for r in range(3):
                if r != i:
                    k = m[r][i] / m[i][i]
                    for c in range(3):
                        m[r][c] -= k * m[i][c]
                    v[r] -= k * v[i]
        return [v[i] / m[i][i] for i in range(3)]
    return solve(0), solve(1)

AFF = _fit_affine()
def _aff(lat, lon):
    return (AFF[0][0] * lon + AFF[0][1] * lat + AFF[0][2], AFF[1][0] * lon + AFF[1][1] * lat + AFF[1][2])
_RES = [(_aff(*ANCHOR_GEO[s]), (by_id[s]["map"][0] - _aff(*ANCHOR_GEO[s])[0], by_id[s]["map"][1] - _aff(*ANCHOR_GEO[s])[1]))
        for s in ANCHOR_GEO]
def geo_xy(lat, lon):
    p = _aff(lat, lon)
    sw = sx = sy = 0.0
    for q, r in _RES:
        d2 = (p[0] - q[0]) ** 2 + (p[1] - q[1]) ** 2
        w = 1.0 / (d2 + 0.3) ** 1.5
        sw += w; sx += w * r[0]; sy += w * r[1]
    return (p[0] + sx / sw, p[1] + sy / sw)

name_pos = {}
for d in stations:
    name_pos.setdefault(d["name"], d["map"])

def slug(en):
    s = "".join(ch.lower() if ch.isalnum() else "_" for ch in en)
    while "__" in s:
        s = s.replace("__", "_")
    return s.strip("_")

def add_line(line, rows, ext_tf=None):
    """rows: "한글|English|lat,lon" (위경도 생략 가능). 돌려주는 값: 역 id 목록(하행 순서)"""
    ext_tf = ext_tf or {}
    parsed = []
    for r in rows:
        parts = r.split("|")
        name, en = parts[0], parts[1]
        ll = None
        fixed = None
        if len(parts) > 2 and parts[2].startswith("@"):
            fixed = tuple(float(v) for v in parts[2][1:].split(","))   # 노선도 좌표를 직접 지정
        elif len(parts) > 2 and parts[2]:
            ll = tuple(float(v) for v in parts[2].split(","))
        parsed.append((name, en, ll, fixed))
    pos = [None] * len(parsed)
    for i, (name, en, ll, fixed) in enumerate(parsed):
        if name in name_pos:
            pos[i] = tuple(name_pos[name])
        elif fixed:
            pos[i] = fixed
        elif ll:
            pos[i] = geo_xy(*ll)
    known = [i for i, p in enumerate(pos) if p is not None]
    assert known and known[0] == 0 and known[-1] == len(pos) - 1, (line, parsed[0][0], parsed[-1][0])
    for a, b in zip(known, known[1:]):
        for i in range(a + 1, b):
            f = (i - a) / (b - a)
            pos[i] = (pos[a][0] + (pos[b][0] - pos[a][0]) * f, pos[a][1] + (pos[b][1] - pos[a][1]) * f)
    ids = []
    for i, (name, en, ll, fixed) in enumerate(parsed):
        sid = "l%s_%s" % (line, slug(en))
        st(sid, name, en, pos[i], line, ext_tf.get(name))
        name_pos.setdefault(name, by_id[sid]["map"])
        ids.append(sid)
    return ids

def runs_for(ids, base=120, long_pairs=None):
    long_pairs = long_pairs or {}
    out = []
    for a, b in zip(ids, ids[1:]):
        pa, pb = by_id[a]["map"], by_id[b]["map"]
        d = ((pa[0] - pb[0]) ** 2 + (pa[1] - pb[1]) ** 2) ** 0.5
        sec = int(round(max(90, min(240, 60 + d * 70)) / 10.0)) * 10
        out.append(long_pairs.get(by_id[b]["name"], sec))
    return out

L3 = add_line("3", [
    "대화|Daehwa|37.6763,126.7473", "주엽|Juyeop", "정발산|Jeongbalsan|37.6596,126.7733", "마두|Madu",
    "백석|Baekseok|37.6431,126.7880", "대곡|Daegok|37.6317,126.8110", "화정|Hwajeong|37.6345,126.8326",
    "원당|Wondang|37.6532,126.8429", "원흥|Wonheung", "삼송|Samsong|37.6531,126.8955", "지축|Jichuk|37.6481,126.9137",
    "구파발|Gupabal|37.6367,126.9187", "연신내|Yeonsinnae|37.6190,126.9210", "불광|Bulgwang|37.6104,126.9298",
    "녹번|Nokbeon", "홍제|Hongje|37.5890,126.9437", "무악재|Muakjae", "독립문|Dongnimmun|37.5745,126.9578",
    "경복궁|Gyeongbokgung|37.5757,126.9735", "안국|Anguk|37.5765,126.9854", "종로3가|Jongno 3-ga",
    "을지로3가|Euljiro 3-ga", "충무로|Chungmuro|37.5612,126.9942", "동대입구|Dongguk Univ.|37.5590,127.0053",
    "약수|Yaksu|37.5543,127.0107", "금호|Geumho|37.5482,127.0158", "옥수|Oksu|37.5405,127.0177",
    "압구정|Apgujeong|37.5270,127.0284", "신사|Sinsa|37.5164,127.0203", "잠원|Jamwon|37.5129,127.0112",
    "고속터미널|Express Bus Terminal", "교대|Seoul Nat'l Univ. of Education", "남부터미널|Nambu Bus Terminal|37.4850,127.0161",
    "양재|Yangjae|37.4842,127.0346", "매봉|Maebong|37.4869,127.0467", "도곡|Dogok|37.4909,127.0554",
    "대치|Daechi|37.4946,127.0634", "학여울|Hangnyeoul|37.4966,127.0717", "대청|Daecheong|37.4937,127.0795",
    "일원|Irwon|37.4837,127.0843", "수서|Suseo|37.4873,127.1018", "가락시장|Garak Market|37.4925,127.1182",
    "경찰병원|Police Hospital|37.4957,127.1243", "오금|Ogeum|37.5021,127.1281",
], {"대화": None, "대곡": ["경의·중앙선", "서해선", "GTX-A"], "원당": None, "충무로": None, "옥수": ["경의·중앙선"],
    "신사": ["신분당선"], "양재": ["신분당선"], "도곡": ["수인·분당선"], "수서": ["수인·분당선", "SRT"]})
chain("line3", 8, L3, runs_for(L3), "오금", "대화")

L4 = add_line("4", [
    "진접|Jinjeop|37.7203,127.2033", "오남|Onam|37.7059,127.1923", "별내별가람|Byeollae Byeolgaram|37.6720,127.1170",
    "당고개|Danggogae|37.6702,127.0794", "상계|Sanggye|37.6608,127.0734", "노원|Nowon|37.6556,127.0616",
    "창동|Changdong", "쌍문|Ssangmun|37.6486,127.0346", "수유|Suyu|37.6380,127.0257", "미아|Mia|37.6266,127.0260",
    "미아사거리|Miasageori|37.6133,127.0300", "길음|Gireum|37.6033,127.0251", "성신여대입구|Sungshin Women's Univ.|37.5926,127.0164",
    "한성대입구|Hansung Univ.|37.5885,127.0063", "혜화|Hyehwa|37.5822,127.0019", "동대문|Dongdaemun",
    "동대문역사문화공원|Dongdaemun History & Culture Park", "충무로|Chungmuro", "명동|Myeongdong|37.5609,126.9863",
    "회현|Hoehyeon|37.5585,126.9782", "서울역|Seoul Station", "숙대입구|Sookmyung Women's Univ.|37.5448,126.9721",
    "삼각지|Samgakji|37.5347,126.9730", "신용산|Sinyongsan|37.5292,126.9679", "이촌|Ichon|37.5222,126.9742",
    "동작|Dongjak", "총신대입구(이수)|Chongshin Univ. (Isu)|37.4868,126.9819", "사당|Sadang",
    "남태령|Namtaeryeong|37.4639,126.9891", "선바위|Seonbawi|37.4519,127.0020", "경마공원|Seoul Racecourse Park|37.4440,127.0077",
    "대공원|Seoul Grand Park|37.4357,127.0063", "과천|Gwacheon|37.4330,126.9965", "정부과천청사|Gov't Complex Gwacheon|37.4265,126.9898",
    "인덕원|Indeogwon|37.4015,126.9768", "평촌|Pyeongchon|37.3943,126.9636", "범계|Beomgye|37.3898,126.9508",
    "금정|Geumjeong", "산본|Sanbon|@-4.0,14.0", "수리산|Surisan|@-4.8,14.5", "대야미|Daeyami|@-5.6,15.0",
    "반월|Banwol|@-6.4,15.5", "상록수|Sangnoksu|@-7.3,15.8", "한대앞|Hanyang Univ. at Ansan|@-8.1,15.8",
    "중앙|Jungang|@-8.9,15.8", "고잔|Gojan|@-9.7,15.8", "초지|Choji|@-10.5,15.8",
    "안산|Ansan|@-11.3,15.6", "신길온천|Singil Oncheon|@-12.0,15.1", "정왕|Jeongwang|@-12.6,14.5",
    "오이도|Oido|@-13.1,13.9",
], {"별내별가람": None, "이촌": ["경의·중앙선"], "인덕원": None, "한대앞": ["수인·분당선"], "중앙": ["수인·분당선"],
    "초지": ["서해선", "수인·분당선"], "오이도": ["수인·분당선"]})
chain("line4", 9, L4, runs_for(L4), "사당·안산·오이도", "당고개·진접")

L5 = add_line("5", [
    "방화|Banghwa|37.5774,126.8127", "개화산|Gaehwasan|37.5725,126.8064", "김포공항|Gimpo Int'l Airport",
    "송정|Songjeong|37.5612,126.8114", "마곡|Magok|37.5602,126.8254", "발산|Balsan|37.5585,126.8376",
    "우장산|Ujangsan|37.5482,126.8361", "화곡|Hwagok|37.5414,126.8404", "까치산|Kkachisan", "신정|Sinjeong|37.5250,126.8561",
    "목동|Mok-dong|37.5260,126.8648", "오목교|Omokgyo|37.5243,126.8750", "양평|Yangpyeong|37.5254,126.8857",
    "영등포구청|Yeongdeungpo-gu Office", "영등포시장|Yeongdeungpo Market|37.5226,126.9050", "신길|Singil", "여의도|Yeouido",
    "여의나루|Yeouinaru|37.5271,126.9329", "마포|Mapo|37.5397,126.9459", "공덕|Gongdeok|37.5443,126.9516",
    "애오개|Aeogae|37.5536,126.9567", "충정로|Chungjeongno", "서대문|Seodaemun|37.5658,126.9666",
    "광화문|Gwanghwamun|37.5710,126.9768", "종로3가|Jongno 3-ga", "을지로4가|Euljiro 4-ga",
    "동대문역사문화공원|Dongdaemun History & Culture Park", "청구|Cheonggu|37.5603,127.0138", "신금호|Singeumho|37.5545,127.0206",
    "행당|Haengdang|37.5574,127.0295", "왕십리|Wangsimni", "마장|Majang|37.5661,127.0430", "답십리|Dapsimni|37.5669,127.0525",
    "장한평|Janghanpyeong|37.5614,127.0645", "군자|Gunja|37.5571,127.0794", "아차산|Achasan|37.5516,127.0896",
    "광나루|Gwangnaru|37.5452,127.1033", "천호|Cheonho|37.5386,127.1236", "강동|Gangdong|37.5358,127.1325",
    "길동|Gil-dong|37.5381,127.1400", "굽은다리|Gubeundari|37.5456,127.1427", "명일|Myeongil|37.5513,127.1440",
    "고덕|Godeok|37.5550,127.1543", "상일동|Sangil-dong|37.5567,127.1660", "강일|Gangil|37.5575,127.1758",
    "미사|Misa|37.5630,127.1929", "하남풍산|Hanam Pungsan|37.5523,127.2036", "하남시청|Hanam City Hall|37.5420,127.2060",
    "하남검단산|Hanam Geomdansan|37.5398,127.2235",
], {"김포공항": None, "공덕": ["경의·중앙선", "공항철도"], "왕십리": None})
chain("line5", 10, L5, runs_for(L5), "하남검단산·마천", "방화")
L5M = add_line("5", [
    "강동|Gangdong", "둔촌동|Dunchon-dong|37.5278,127.1362", "올림픽공원|Olympic Park", "방이|Bangi|37.5085,127.1263",
    "오금|Ogeum", "개롱|Gaerong|37.4980,127.1348", "거여|Geoyeo|37.4934,127.1440", "마천|Macheon|37.4950,127.1525",
])
chain("line5_macheon", 11, L5M, runs_for(L5M), "마천", "방화")

L6 = add_line("6", [
    "구산|Gusan|37.6113,126.9172", "연신내|Yeonsinnae", "독바위|Dokbawi|37.6185,126.9330", "불광|Bulgwang",
    "역촌|Yeokchon|37.6060,126.9227", "응암|Eungam|37.5986,126.9155", "새절|Saejeol|37.5911,126.9135",
    "증산|Jeungsan|37.5838,126.9097", "디지털미디어시티|Digital Media City|37.5772,126.8996",
    "월드컵경기장|World Cup Stadium|37.5695,126.8994", "마포구청|Mapo-gu Office|37.5635,126.9035", "망원|Mangwon|37.5560,126.9101",
    "합정|Hapjeong", "상수|Sangsu|37.5478,126.9228", "광흥창|Gwangheungchang|37.5475,126.9319", "대흥|Daeheung|37.5478,126.9420",
    "공덕|Gongdeok", "효창공원앞|Hyochang Park|37.5391,126.9614", "삼각지|Samgakji", "녹사평|Noksapyeong|37.5345,126.9866",
    "이태원|Itaewon|37.5345,126.9943", "한강진|Hangangjin|37.5397,127.0018", "버티고개|Beotigogae|37.5480,127.0072",
    "약수|Yaksu", "청구|Cheonggu", "신당|Sindang", "동묘앞|Dongmyo", "창신|Changsin|37.5797,127.0151",
    "보문|Bomun|37.5852,127.0193", "안암|Anam|37.5862,127.0291", "고려대|Korea Univ.|37.5904,127.0362",
    "월곡|Wolgok|37.6019,127.0415", "상월곡|Sangwolgok|37.6066,127.0486", "돌곶이|Dolgoji|37.6103,127.0566", "석계|Seokgye",
    "태릉입구|Taereung|37.6178,127.0750", "화랑대|Hwarangdae|37.6203,127.0841", "봉화산|Bonghwasan|37.6173,127.0915",
    "신내|Sinnae|37.6129,127.1035",
], {"디지털미디어시티": ["경의·중앙선", "공항철도"], "효창공원앞": ["경의·중앙선"], "보문": ["우이신설선"], "신내": ["경춘선"]})
chain("line6", 12, L6, runs_for(L6), "신내", "응암순환",
      comment="6호선: 실제로는 응암~역촌~불광~독바위~연신내~구산이 한 방향 순환이지만 게임에서는 구산까지 이어진 한 줄로 단순화")

L7 = add_line("7", [
    "장암|Jangam|37.7003,127.0532", "도봉산|Dobongsan", "수락산|Suraksan|37.6779,127.0553", "마들|Madeul|37.6648,127.0577",
    "노원|Nowon", "중계|Junggye|37.6448,127.0641", "하계|Hagye|37.6363,127.0679", "공릉|Gongneung|37.6256,127.0729",
    "태릉입구|Taereung", "먹골|Meokgol|37.6106,127.0776", "중화|Junghwa|37.6025,127.0792", "상봉|Sangbong|37.5965,127.0852",
    "면목|Myeonmok|37.5887,127.0875", "사가정|Sagajeong|37.5809,127.0886", "용마산|Yongmasan|37.5738,127.0866",
    "중곡|Junggok|37.5658,127.0842", "군자|Gunja", "어린이대공원|Children's Grand Park|37.5480,127.0746", "건대입구|Konkuk Univ.",
    "자양|Jayang|37.5314,127.0665", "청담|Cheongdam|37.5190,127.0533", "강남구청|Gangnam-gu Office|37.5172,127.0412",
    "학동|Hakdong|37.5143,127.0317", "논현|Nonhyeon|37.5110,127.0215", "반포|Banpo|37.5081,127.0115",
    "고속터미널|Express Bus Terminal", "내방|Naebang|37.4876,126.9935", "총신대입구(이수)|Chongshin Univ. (Isu)",
    "남성|Namseong|37.4846,126.9711", "숭실대입구|Soongsil Univ.|37.4963,126.9536", "상도|Sangdo|37.5029,126.9480",
    "장승배기|Jangseungbaegi|37.5048,126.9391", "신대방삼거리|Sindaebang Samgeori|37.4997,126.9282",
    "보라매|Boramae|37.4998,126.9205", "신풍|Sinpung|37.5001,126.9091", "대림|Daerim", "남구로|Namguro|37.4860,126.8873",
    "가산디지털단지|Gasan Digital Complex", "철산|Cheolsan|37.4762,126.8679", "광명사거리|Gwangmyeong Sageori|37.4792,126.8549",
    "천왕|Cheonwang|37.4866,126.8387", "온수|Onsu", "까치울|Kkachiul|37.5063,126.8110",
    "부천종합운동장|Bucheon Stadium|37.5050,126.7975", "춘의|Chunui|37.5038,126.7872", "신중동|Sinjung-dong|37.5030,126.7760",
    "부천시청|Bucheon City Hall|37.5047,126.7633", "상동|Sang-dong|37.5058,126.7531", "삼산체육관|Samsan Gymnasium|37.5065,126.7420",
    "굴포천|Gulpocheon|37.5068,126.7313", "부평구청|Bupyeong-gu Office|37.5084,126.7206", "산곡|Sangok|37.5097,126.7016",
    "석남|Seongnam|37.5064,126.6767",
], {"상봉": ["경의·중앙선", "경춘선"], "강남구청": ["수인·분당선"], "보라매": ["신림선"], "부천종합운동장": ["서해선"],
    "부평구청": ["인천1호선"], "석남": ["인천2호선"]})
chain("line7", 13, L7, runs_for(L7), "석남", "장암")

L8 = add_line("8", [
    "별내|Byeollae|37.6479,127.1271", "다산|Dasan|37.6243,127.1497", "동구릉|Donggureung|37.6107,127.1385",
    "구리|Guri|37.6034,127.1434", "장자호수공원|Jangja Lake Park|37.5856,127.1373", "암사역사공원|Amsa History Park|37.5609,127.1294",
    "암사|Amsa|37.5502,127.1276", "천호|Cheonho", "강동구청|Gangdong-gu Office|37.5303,127.1206",
    "몽촌토성|Mongchontoseong|37.5172,127.1123", "잠실|Jamsil", "석촌|Seokchon", "송파|Songpa|37.4998,127.1123",
    "가락시장|Garak Market", "문정|Munjeong|37.4858,127.1225", "장지|Jangji|37.4786,127.1262", "복정|Bokjeong|37.4705,127.1267",
    "남위례|Namwirye|37.4627,127.1394", "산성|Sanseong|37.4570,127.1500", "남한산성입구|Namhansanseong|37.4513,127.1597",
    "단대오거리|Dandae Ogeori|37.4450,127.1567", "신흥|Sinheung|37.4410,127.1477", "수진|Sujin|37.4374,127.1407",
    "모란|Moran|37.4321,127.1290",
], {"별내": ["경춘선"], "구리": ["경의·중앙선"], "복정": ["수인·분당선"], "모란": ["수인·분당선"]})
chain("line8", 14, L8, runs_for(L8), "모란", "별내")

# ── 역 번호 (역명판 동그라미 안 숫자, 실제 번호 체계를 따르되 근사치) ──
def set_codes(ids, start, prefix=""):
    for k, sid in enumerate(ids):
        if sid in by_id and "code" not in by_id[sid]:
            by_id[sid]["code"] = "%s%d" % (prefix, start + k)
gw = [s[0] for s in north]
set_codes(gw[gw.index("soyosan"):], 100)                       # 소요산 100 … 시청 132
set_codes([s[0] for s in trunk][1:], 133)                       # 서울역 133 … 구로 141
set_codes([s[0] for s in gyeongin][1:], 142)                    # 구일 142 … 인천 161
set_codes([s[0] for s in gyeongbu][1:], 142, "P")               # 가산디지털단지 P142 …
set_codes(["l2_" + x[0] for x in L2], 201)                      # 시청 201 … 충정로 243
for k, sid in enumerate(["l2_yongdap", "l2_sindap", "l2_yongdu", "l2_sinseol"]):
    by_id[sid]["code"] = "211-%d" % (k + 1)
for k, sid in enumerate(["l2_dorimcheon", "l2_yangcheon_gu", "l2_sinjeong_ne", "l2_kkachisan"]):
    by_id[sid]["code"] = "234-%d" % (k + 1)
set_codes(L3, 309)                                              # 대화 309 … 오금 352
set_codes(L4[:3], 405)                                          # 진접 405, 오남 406, 별내별가람 407
set_codes(L4[3:], 409)                                          # 당고개 409 …
set_codes(L5, 510)                                              # 방화 510 …
set_codes(L5M[1:], 549, "P")                                    # 둔촌동 P549 … 마천
for code, sid in zip(range(615, 609, -1), L6[:6]):              # 응암순환: 구산 615 … 응암 610
    by_id[sid]["code"] = str(code)
set_codes(L6[6:], 616)                                          # 새절 616 … 신내
set_codes(L7, 709)                                              # 장암 709 …
set_codes(L8[L8.index("l8_amsa") - 6:], 804)                    # 별내 804 … 암사 810 … 모란
set_codes(["l9_" + x[0] for x in L9], 901)                      # 개화 901 … 중앙보훈병원 938

# ── 지하 / 지상 ─────────────────────────────────────────
# under: true면 지하역 (열차 안 창밖이 터널, 승강장도 지하). 지하역과 지상역 사이 구간 가운데쯤에 터널 입구가 있다.
# 1호선은 서울역~청량리(서울 지하 구간)만 지하, 2~9호선은 아래 지상 구간을 빼면 지하 (게임용 근사치).
LINE1_UNDER = {"seoul", "cityhall", "jonggak", "jongno3", "jongno5", "dongdaemun", "dongmyo", "sinseol", "jegi", "cheongnyangni"}
GROUND = {
    # 2호선: 한양대~잠실나루(성수 고가·잠실철교), 신대방~신도림 고가, 당산(당산철교), 성수·신정지선 일부
    "l2_hanyang", "l2_ttukseom", "l2_seongsu", "l2_konkuk", "l2_guui", "l2_gangbyeon", "l2_jamsilnaru",
    "l2_sindaebang", "l2_daerim", "l2_sindorim", "l2_dangsan", "l2_yongdap", "l2_sindap", "l2_dorimcheon", "l2_yangcheon_gu",
    # 3호선: 대곡~지축(일산선 지상), 옥수(동호대교)
    "l3_daegok", "l3_wondang", "l3_wonheung", "l3_samsong", "l3_jichuk", "l3_oksu",
    # 4호선: 창동~당고개 고가, 동작(동작대교), 금정~오이도(안산선)
    "l4_danggogae", "l4_sanggye", "l4_nowon", "l4_changdong", "l4_dongjak",
    "l4_geumjeong", "l4_sanbon", "l4_surisan", "l4_daeyami", "l4_banwol", "l4_sangnoksu", "l4_hanyang_univ_at_ansan",
    "l4_jungang", "l4_gojan", "l4_choji", "l4_ansan", "l4_singil_oncheon", "l4_jeongwang", "l4_oido",
    # 7호선: 장암·도봉산, 자양(청담대교)
    "l7_jangam", "l7_dobongsan", "l7_jayang",
}
for d in stations:
    sid = d["id"]
    if d["line"] == "1":
        d["under"] = sid in LINE1_UNDER
    else:
        d["under"] = sid not in GROUND
missing = [g for g in GROUND if g not in by_id]
assert not missing, missing

# 노선도 가독성: 새 호선 역끼리(또는 기존 역과) 너무 붙어 있으면 조금씩 밀어 낸다 (1·2·9호선 역은 그대로)
MIN_GAP = 0.55
groups = {}
for d in stations:
    groups.setdefault(d["name"], []).append(d)
names = list(groups)
fixed = {n for n in names if any(not d["id"].startswith(("l3_", "l4_", "l5_", "l6_", "l7_", "l8_")) for d in groups[n])}
orig = {n: tuple(groups[n][0]["map"]) for n in names}
pos = {n: list(groups[n][0]["map"]) for n in names}
for it in range(300):
    moved = 0.0
    for a_i in range(len(names)):
        na = names[a_i]
        for nb in names[a_i + 1:]:
            if na in fixed and nb in fixed:
                continue
            dx = pos[nb][0] - pos[na][0]
            dy = pos[nb][1] - pos[na][1]
            if abs(dx) > MIN_GAP or abs(dy) > MIN_GAP:
                continue
            d = (dx * dx + dy * dy) ** 0.5
            if d >= MIN_GAP:
                continue
            if d < 1e-6:
                dx, dy, d = 0.01, 0.0, 0.01
            push = (MIN_GAP - d) * 0.5
            ux, uy = dx / d, dy / d
            wa = 0.0 if na in fixed else (1.0 if nb in fixed else 0.5)
            wb = 0.0 if nb in fixed else (1.0 if na in fixed else 0.5)
            pos[na][0] -= ux * push * 2 * wa; pos[na][1] -= uy * push * 2 * wa
            pos[nb][0] += ux * push * 2 * wb; pos[nb][1] += uy * push * 2 * wb
            moved += push
    for n in names:
        if n not in fixed:   # 원래 자리 쪽으로 살짝 당긴다
            pos[n][0] += (orig[n][0] - pos[n][0]) * 0.02
            pos[n][1] += (orig[n][1] - pos[n][1]) * 0.02
    if moved < 1e-4:
        break
for n in names:
    if n not in fixed:
        for d in groups[n]:
            d["map"] = [round(pos[n][0], 2), round(pos[n][1], 2)]
close = []
for a_i in range(len(names)):
    for nb in names[a_i + 1:]:
        na = names[a_i]
        dd = ((pos[na][0] - pos[nb][0]) ** 2 + (pos[na][1] - pos[nb][1]) ** 2) ** 0.5
        if dd < 0.4 and not (na in fixed and nb in fixed):
            close.append((na, nb, round(dd, 2)))
print("가까운 역 쌍:", len(close), close[:10])

# 환승 안내 문구(transfer): 게임에 있는 다른 호선(같은 이름 역)을 앞에, 게임 밖 노선은 뒤에
GAME_LINES = sorted({d["line"] for d in stations})
lines_by_name = {}
for d in stations:
    lines_by_name.setdefault(d["name"], set()).add(d["line"])
for d in stations:
    others = ["%s호선" % l for l in sorted(lines_by_name[d["name"]]) if l != d["line"]]
    ext = [t for t in d.get("transfer", []) if not (t.endswith("호선") and t[:-2] in GAME_LINES)]
    tf = others + ext
    if tf:
        d["transfer"] = tf
    elif "transfer" in d:
        del d["transfer"]

def last_names(ids, k):
    return by_id[ids[-1]]["name"] if k == "down" else by_id[ids[0]]["name"]

NEW_SERVICES = [
    {"id": "L3_LOCAL", "kind": "local", "line": "3", "route": [L3[0], L3[-1]], "stops": "all",
     "down_labels": ["오금"], "up_labels": ["대화"], "first": "05:30", "last": "23:40", "headway_min": 7,
     "down_offset_min": 1, "up_offset_min": 4, "dwell_sec": 30},
    {"id": "L3_GUPABAL", "kind": "local", "line": "3", "route": ["l3_gupabal", "l3_ogeum"], "stops": "all",
     "down_labels": ["오금"], "up_labels": ["구파발"], "first": "06:00", "last": "22:30", "headway_min": 14,
     "down_offset_min": 5, "up_offset_min": 9, "dwell_sec": 30},
    {"id": "L4_LOCAL", "kind": "local", "line": "4", "route": [L4[0], L4[-1]], "stops": "all",
     "down_labels": ["오이도"], "up_labels": ["진접"], "first": "05:30", "last": "23:30", "headway_min": 12,
     "down_offset_min": 0, "up_offset_min": 5, "dwell_sec": 30},
    {"id": "L4_ANSAN", "kind": "local", "line": "4", "route": ["l4_danggogae", "l4_ansan"], "stops": "all",
     "down_labels": ["안산"], "up_labels": ["당고개"], "first": "05:40", "last": "23:20", "headway_min": 12,
     "down_offset_min": 6, "up_offset_min": 11, "dwell_sec": 30},
    # 4호선 급행: 진접~오이도. 큰 역과 환승역에만 선다 (정차역은 플레이마다 조금씩 바뀐다)
    {"id": "E4_EXPRESS", "kind": "express", "line": "4", "route": [L4[0], L4[-1]],
     "stops": ["l4_jinjeop", "l4_danggogae", "l4_nowon", "l4_changdong", "l4_suyu", "l4_miasageori", "l4_sungshin_women_s_univ",
               "l4_hyehwa", "l4_dongdaemun", "l4_dongdaemun_history_culture_park", "l4_chungmuro", "l4_seoul_station",
               "l4_samgakji", "l4_ichon", "l4_dongjak", "l4_chongshin_univ_isu", "l4_sadang", "l4_gwacheon", "l4_indeogwon",
               "l4_beomgye", "l4_geumjeong", "l4_sanbon", "l4_sangnoksu", "l4_jungang", "l4_choji", "l4_ansan",
               "l4_jeongwang", "l4_oido"],
     "down_labels": ["오이도"], "up_labels": ["진접"], "first": "06:00", "last": "22:30", "headway_min": 20,
     "down_offset_min": 9, "up_offset_min": 15, "dwell_sec": 30, "run_factor": 0.78},
    {"id": "L5_HANAM", "kind": "local", "line": "5", "route": [L5[0], L5[-1]], "stops": "all",
     "down_labels": ["하남검단산"], "up_labels": ["방화"], "first": "05:30", "last": "23:40", "headway_min": 10,
     "down_offset_min": 0, "up_offset_min": 3, "dwell_sec": 30},
    {"id": "L5_MACHEON", "kind": "local", "line": "5", "route": [L5[0], "l5_gangdong", L5M[-1]], "stops": "all",
     "down_labels": ["마천"], "up_labels": ["방화"], "first": "05:35", "last": "23:30", "headway_min": 10,
     "down_offset_min": 5, "up_offset_min": 8, "dwell_sec": 30},
    {"id": "L6_LOCAL", "kind": "local", "line": "6", "route": [L6[0], L6[-1]], "stops": "all",
     "down_labels": ["신내"], "up_labels": ["응암순환"], "first": "05:30", "last": "23:30", "headway_min": 8,
     "down_offset_min": 2, "up_offset_min": 6, "dwell_sec": 30},
    {"id": "L7_LOCAL", "kind": "local", "line": "7", "route": [L7[0], L7[-1]], "stops": "all",
     "down_labels": ["석남"], "up_labels": ["장암"], "first": "05:30", "last": "23:30", "headway_min": 8,
     "down_offset_min": 0, "up_offset_min": 4, "dwell_sec": 30},
    {"id": "L7_ONSU", "kind": "local", "line": "7", "route": ["l7_dobongsan", "l7_onsu"], "stops": "all",
     "down_labels": ["온수"], "up_labels": ["도봉산"], "first": "06:00", "last": "22:30", "headway_min": 16,
     "down_offset_min": 6, "up_offset_min": 10, "dwell_sec": 30},
    {"id": "L8_LOCAL", "kind": "local", "line": "8", "route": [L8[0], L8[-1]], "stops": "all",
     "down_labels": ["모란"], "up_labels": ["별내"], "first": "05:30", "last": "23:30", "headway_min": 8,
     "down_offset_min": 1, "up_offset_min": 5, "dwell_sec": 30},
]
# 3·5·7호선 단거리 급행: 끝에서 출발해 중간에서 회차 (40분 간격, 정차역은 플레이마다 완행의 1/2~2/3로 정해진다)
def short_express(sid_, line, a_, b_, down_lbl, up_lbl, off_d, off_u):
    return {"id": sid_, "kind": "express", "line": line, "route": [a_, b_], "stops": [a_, b_],
            "down_labels": [down_lbl], "up_labels": [up_lbl], "first": "06:10", "last": "22:30", "headway_min": 40,
            "down_offset_min": off_d, "up_offset_min": off_u, "dwell_sec": 30, "run_factor": 0.78}
NEW_SERVICES += [
    short_express("E3_NORTH", "3", "l3_daehwa", "l3_jongno_3_ga", "종로3가", "대화", 3, 17),
    short_express("E3_SOUTH", "3", "l3_express_bus_terminal", "l3_ogeum", "오금", "고속터미널", 23, 8),
    short_express("E5_WEST", "5", "l5_banghwa", "l5_yeouido", "여의도", "방화", 6, 21),
    short_express("E5_EAST", "5", "l5_wangsimni", "l5_hanam_geomdansan", "하남검단산", "왕십리", 26, 11),
    short_express("E7_NORTH", "7", "l7_jangam", "l7_konkuk_univ", "건대입구", "장암", 9, 29),
    short_express("E7_SOUTH", "7", "l7_daerim", "l7_seongnam", "석남", "대림", 31, 14),
]
for sv in NEW_SERVICES:
    for sid in sv["route"] + (sv["stops"] if isinstance(sv["stops"], list) else []):
        assert sid in by_id, (sv["id"], sid)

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

# ── 2호선 순환: 4구간 이어달리기 ─────────────────────────
# 순환선을 4구간(을지로입구·구의·서초·문래에서 나눔)으로 나누고, 한 구간을 다 달린 열차는 그 역에서 다음 구간 열차로
# 그대로 이어서 달린다(게임에서는 같은 차량, 승객은 내리지 않아도 된다). 그래서 "내선순환" 열차가 중간에 끝나지 않는다.
# 다음 구간 열차는 앞 구간 열차가 닿은 뒤 정차 시간만큼 서 있다가 떠나도록 출발 시각(offset)을 맞춘다.
loop_ids = ["l2_" + x[0] for x in L2]
DWELL = 30
HEAD = 4 * 60
N2 = len(loop_ids)
BOUND = [1, 12, 23, 34]   # 을지로입구, 구의, 서초, 문래 (환승역·갈림역이 아닌 역)
def seg_stations(k):
    a, b = BOUND[k], BOUND[(k + 1) % 4]
    out = [a]
    i = a
    while i != b:
        i = (i + 1) % N2
        out.append(i)
    return out
def seg_travel(k):
    idx = seg_stations(k)
    run = sum(runs2[idx[j]] for j in range(len(idx) - 1))   # runs2[i] = i → i+1
    return run + DWELL * (len(idx) - 2)
down_off = [0.0] * 4
for k in range(3):
    down_off[k + 1] = (down_off[k] + seg_travel(k) + DWELL) % HEAD
up_off = [0.0] * 4
up_off[3] = 120.0
for k in range(3, 0, -1):
    up_off[k - 1] = (up_off[k] + seg_travel(k) + DWELL) % HEAD
LOOP_SERVICES = []
for k in range(4):
    idx = seg_stations(k)
    mid = idx[len(idx) // 2]
    LOOP_SERVICES.append({"id": "L2_LOOP_" + "ABCD"[k], "kind": "local", "line": "2", "loop": True,
        "route": [loop_ids[idx[0]], loop_ids[mid], loop_ids[idx[-1]]], "stops": "all",
        "down_labels": ["외선순환"], "up_labels": ["내선순환"],
        "first": "05:30", "last": "23:50", "headway_min": HEAD / 60.0,
        "down_offset_min": round(down_off[k] / 60.0, 3), "up_offset_min": round(up_off[k] / 60.0, 3), "dwell_sec": DWELL})
services[10:10] = LOOP_SERVICES
services += NEW_SERVICES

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
