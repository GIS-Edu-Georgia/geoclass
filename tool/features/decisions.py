"""Decisions made by hand for build_peaks.py, by OpenStreetMap node id. PROPOSED to the owner, not yet confirmed."""

# Level 1: the summits offered first. A proposal: well known, or the known one of its region.
KNOWN = {
    427961128: 'შხარა', 2364348716: 'მთავარი ჯანღა', 2630983761: 'თეთნულდი', 2364348714: 'შოთა რუსთაველი',
    3603876755: 'სამხრეთ უშბა', 427961079: 'გისტოლა', 427961178: 'აილამა', 1610896832: 'ლაილა', 427961488: 'ჭანჭახი',
    4375878290: 'ხვამლი', 427975406: 'მყინვარწვერი', 427975400: 'ჯიმარა', 427975552: 'შანი', 3745034746: 'ჭაუხი',
    6792504330: 'დიდი ბორბალო', 4953120160: 'თებულოსმთა', 427976044: 'დიკლოსმთა', 427975937: 'ქომიტო',
    928066809: 'შავიკლდე', 4216232795: 'ცივი', 2665327753: 'ყელის ვულკანი', 413372274: 'ზილგახოხი',
    557830270: 'დიდი აბული', 2839841765: 'სამსარი', 11861737996: 'ემლიქლი', 2195709541: 'მეფისწყარო',
    3704172039: 'საყორნია', 3704174085: 'ხინო', 4418528645: 'მტირალა', 5856691671: 'ლომისმთა',
    1014750796: 'აგეფსთა', 14255719532: 'ხოჯალი', 2971963454: 'მამძიშხა',
}

# Other names to accept in an answer.
ALSO = {
    427975406: ['ყაზბეგი'],
    3603876755: ['უშბა'],
}

# Well-known summits let through although OpenStreetMap is over 100 m higher than SRTM. The highest ground nearby is
# within 200 m of the point, or the 30 m grid cuts off a sharp top (Ushba, Chaukhi). The heights still need the owner's
# check, Khvamli's (2002 m, SRTM 1890 m) above all.
SHARP = {3603876755, 427961488, 3745034746, 4375878290}
