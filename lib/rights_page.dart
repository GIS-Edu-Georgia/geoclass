import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'l10n.dart';
import 'licences_page.dart';

const _contact = 'aigroegsig@gmail.com';

/// Who the reader is, what they may do, and whether that is free or needs a written permission.
typedef WhoMay = ({String who, String may, bool free});

/// Somebody else's material in the app and what its own licence allows.
typedef OtherMaterial = ({String what, String may});

typedef RightsText = ({
  String main,
  String whoTitle,
  List<WhoMay> who,
  String forbiddenTitle,
  List<String> forbidden,
  String sharingTitle,
  List<String> sharing,
  String changingTitle,
  List<String> changing,
  String othersTitle,
  String othersAbout,
  List<OtherMaterial> others,
  String earlierTitle,
  String earlier,
  String askTitle,
  String ask,
  String binding,
});

/// The short form of the GeoClass licence. A change in the licence must be made here too.
const rightsTexts = <String, RightsText>{
  'ka': (
    main:
        'GeoClass უფასოა სწავლისთვის, სწავლებისთვის და ყველა სხვა არაკომერციული მიზნისთვის. '
        'ფულის გამოსამუშავებლად მის გამოყენებას ავტორის წერილობითი ნებართვა სჭირდება.',
    whoTitle: 'ვინ ხართ?',
    who: [
      (
        who: 'მოსწავლე, სტუდენტი, მშობელი',
        may: 'გაქვთ უფასოდ თამაშის და სწავლის უფლება, კლასშიც და სახლშიც.',
        free: true,
      ),
      (who: 'მასწავლებელი', may: 'გაქვთ გაკვეთილზე და საშინაო დავალებისთვის უფასოდ გამოყენების უფლება.', free: true),
      (
        who: 'საჯარო ან კერძო სკოლა, კოლეჯი, უნივერსიტეტი',
        may:
            'გაქვთ სწავლებასა და კვლევაში უფასოდ გამოყენების უფლება, მაშინაც, როცა სწავლა ფასიანია. '
            'GeoClass-ისთვის ცალკე თანხას ნუ აიღებთ.',
        free: true,
      ),
      (
        who: 'ბიბლიოთეკა, მუზეუმი, არაკომერციული ორგანიზაცია, საჯარო დაწესებულება',
        may: 'გაქვთ არაკომერციული საზოგადოებრივი საქმიანობისთვის უფასოდ გამოყენების უფლება.',
        free: true,
      ),
      (who: 'მკვლევარი', may: 'გაქვთ კვლევაში გამოყენების, აღწერის და შედეგების გამოქვეყნების უფლება.', free: true),
      (
        who: 'დეველოპერი',
        may: 'გაქვთ კოდის ნახვის, შეცვლის და უფასოდ გავრცელების უფლება, ქვემოთ მოცემული პირობებით.',
        free: true,
      ),
      (
        who: 'რეპეტიტორი, ფასიანი კურსი ან ტრენინგი',
        may:
            'გჭირდებათ წერილობითი ნებართვა. სკოლასაც სჭირდება კურსისთვის, რომელიც ცალკე იყიდება და '
            'სასწავლო პროგრამის ნაწილი არ არის.',
        free: false,
      ),
      (who: 'კომპანია', may: 'გჭირდებათ წერილობითი ნებართვა. შიდა გამოცდა 30 დღემდე უფასოა.', free: false),
    ],
    forbiddenTitle: 'ნებართვის გარეშე არ გაქვთ უფლება',
    forbidden: [
      'გაყიდოთ GeoClass ან მისი შეცვლილი ვერსია',
      'აიღოთ თანხა მის ჰოსტინგში ან შესთავაზოთ ფასიან ონლაინ სერვისად (SaaS)',
      'აიღოთ თანხა მასზე წვდომაში, დანერგვაში, მხარდაჭერაში ან მის გამოყენებაში სწავლებაში',
      'გამოიყენოთ ფასიან კურსში, ტრენინგში ან რეპეტიტორობაში',
      'დაურთოთ რეკლამა, მიიღოთ სპონსორობა რეკლამის სანაცვლოდ ან გაყიდოთ მონაცემები',
      'ჩართოთ კომერციულ პროდუქტში ან მომსახურებაში, უფასო დამატებადაც კი',
      'თქვენს ვერსიას დაარქვათ GeoClass ან დაადოთ მისი ლოგო',
    ],
    sharingTitle: 'თუ ასლს ან შეცვლილ ვერსიას ავრცელებთ',
    sharing: [
      'გაავრცელეთ უფასოდ და იმავე ლიცენზიით, ლიცენზიის ტექსტთან ერთად.',
      'შეინარჩუნეთ საავტორო უფლების ყველა ჩანაწერი და მიუთითეთ: „ეფუძნება გიორგი კაპანაძის GeoClass-ს“.',
    ],
    changingTitle: 'შეცვლილ ვერსიას კიდევ სჭირდება',
    changing: [
      'საკუთარი სახელი და ხატულა.',
      'მითითება, რა შეიცვალა, ვინ შეცვალა და როდის.',
      'სრული საწყისი კოდი, უფასოდ.',
    ],
    othersTitle: 'სხვისი მასალა GeoClass-ში',
    othersAbout: 'ეს ნაწილები სხვა ავტორებს ეკუთვნის. GeoClass-ის ლიცენზია მათ არ ეხება.',
    others: [
      (
        what: 'OpenStreetMap-ის რუკის მონაცემები (ODbL)',
        may:
            'გამოყენება, კომერციულადაც. მიუთითეთ წყარო; შეცვლილი მონაცემთა ბაზა იმავე ლიცენზიით '
            'გაავრცელეთ.',
      ),
      (
        what: 'OpenTopoMap-ის რუკის სტილი (CC BY-SA)',
        may: 'გამოყენება, კომერციულადაც. მიუთითეთ წყარო; შეცვლილი ვერსია იმავე ლიცენზიით გაავრცელეთ.',
      ),
      (
        what: 'GeoNames-ის ადგილები, ლისაბონის ფოტოები (CC BY 4.0)',
        may: 'გამოყენება, კომერციულადაც. მიუთითეთ ავტორი და ცვლილებები.',
      ),
      (
        what:
            'ბუნებრივი ზონები: RESOLVE Ecoregions 2017, GLWD v2 (HydroSHEDS), WRI Reefs at Risk Revisited (CC BY 4.0)',
        may: 'გამოყენება, კომერციულადაც. მიუთითეთ ავტორი და ცვლილებები.',
      ),
      (
        what: 'მყინვარების კონტურები: Tielidze და სხვ., 2021 (CC BY 4.0)',
        may: 'გამოყენება, კომერციულადაც. მიუთითეთ ავტორი და ცვლილებები.',
      ),
      (
        what: 'UNESCO-ს მსოფლიო მემკვიდრეობის სია (CC BY-SA 4.0)',
        may:
            'გამოყენება, კომერციულადაც. მიუთითეთ წყარო და ცვლილებები; შეცვლილი ვერსია იმავე ლიცენზიით '
            'გაავრცელეთ.',
      ),
      (what: 'დროშები flag-icons (MIT)', may: 'გამოყენება, კომერციულადაც. შეინარჩუნეთ ლიცენზია.'),
      (what: 'Natural Earth, NASA SRTM', may: 'თავისუფალი გამოყენება.'),
      (what: 'სახელმწიფო საზღვარი და მდინარეები (EuroGeographics)', may: 'გამოყენება მათი პირობებით, წყაროს მითითებით.'),
      (
        what: 'Copernicus-ის სიმაღლეები (Copernicus WorldDEM-30)',
        may:
            'გამოყენება მათი პირობებით, წყაროს მითითებით. Copernicus-ის პროგრამაზე კანონით ან დელეგირებით პასუხისმგებელი ორგანიზაციები პასუხს არ აგებენ Copernicus WorldDEM-30-ის არანაირ გამოყენებაზე.',
      ),
      (what: 'ფონტი Noto Sans Georgian (OFL)', may: 'გამოყენება, კომერციულადაც. ფონტს ცალკე ნუ გაყიდით.'),
      (what: 'ფონტი Roboto (Apache 2.0)', may: 'გამოყენება, კომერციულადაც. შეინარჩუნეთ ლიცენზია.'),
      (what: 'კატის ანიმაცია (Lottie Simple License)', may: 'გამოყენება, კომერციულადაც, იმავე ლიცენზიით.'),
      (what: 'პროგრამული ბიბლიოთეკები', may: 'თითოეული თავისი ლიცენზიით. სრული სია:'),
    ],
    earlierTitle: 'ძველი ვერსიები',
    earlier:
        'ლიცენზიის შეცვლამდე გამოქვეყნებული ყველა ვერსია და კოდი MIT ლიცენზიით რჩება. '
        'ის კომერციულ გამოყენებასაც უშვებს.',
    askTitle: 'გჭირდებათ ნებართვა ან არ ხართ დარწმუნებული?',
    ask: 'მოგვწერეთ, ვინ ხართ, რა გსურთ და როგორ არის ჩართული ფული.',
    binding: 'ეს მოკლე ახსნაა. იურიდიული ძალა ლიცენზიის სრულ ტექსტს აქვს.',
  ),
  'en': (
    main:
        'GeoClass is free for learning, teaching and every other non-commercial purpose. '
        'Using it to make money needs the author\'s written permission.',
    whoTitle: 'Who are you?',
    who: [
      (
        who: 'School or university student, parent',
        may: 'You may play and learn for free, in class and at home.',
        free: true,
      ),
      (who: 'Teacher', may: 'You may use it for free in lessons and for homework.', free: true),
      (
        who: 'Public or private school, college, university',
        may:
            'You may use it for free in teaching and research, even if you charge tuition. '
            'Do not charge separately for GeoClass.',
        free: true,
      ),
      (
        who: 'Library, museum, non-profit, public institution',
        may: 'You may use it for free for non-commercial public work.',
        free: true,
      ),
      (who: 'Researcher', may: 'You may use and describe it in research and publish the results.', free: true),
      (who: 'Developer', may: 'You may read, change and share the code for free, on the conditions below.', free: true),
      (
        who: 'Tutor, paid course or training',
        may:
            'You need written permission. So does a school, for a course sold separately from its '
            'regular programme.',
        free: false,
      ),
      (who: 'Company', may: 'You need written permission. An internal trial of up to 30 days is free.', free: false),
    ],
    forbiddenTitle: 'Without permission you may not',
    forbidden: [
      'sell GeoClass or a modified version of it',
      'charge for hosting it or offer it as a paid online service (SaaS)',
      'charge for access to it, for setting it up, for support or for training people to use it',
      'use it in a paid course, training or tutoring',
      'add advertising, take sponsorship in return for advertising, or sell data',
      'include it in a commercial product or service, even as a free extra',
      'call your version GeoClass or use its logo for it',
    ],
    sharingTitle: 'If you share a copy or a modified version',
    sharing: [
      'Share it free of charge and under the same license, with the license text.',
      'Keep every copyright notice and state: “Based on GeoClass by Giorgi Kapanadze”.',
    ],
    changingTitle: 'A modified version also needs',
    changing: [
      'Its own name and icon.',
      'A note of what was changed, by whom and when.',
      'Its complete source code, free of charge.',
    ],
    othersTitle: 'Other people\'s material in GeoClass',
    othersAbout: 'These parts belong to others. The GeoClass license does not apply to them.',
    others: [
      (
        what: 'OpenStreetMap map data (ODbL)',
        may: 'Use, also commercially. Credit the source; share a modified database under the same license.',
      ),
      (
        what: 'OpenTopoMap map style (CC BY-SA)',
        may: 'Use, also commercially. Credit the source; share a modified version under the same license.',
      ),
      (
        what: 'GeoNames places, photos of Lisbon (CC BY 4.0)',
        may: 'Use, also commercially. Credit the author and state changes.',
      ),
      (
        what: 'Natural zones: RESOLVE Ecoregions 2017, GLWD v2 (HydroSHEDS), WRI Reefs at Risk Revisited (CC BY 4.0)',
        may: 'Use, also commercially. Credit the author and state changes.',
      ),
      (
        what: 'Glacier outlines: Tielidze et al., 2021 (CC BY 4.0)',
        may: 'Use, also commercially. Credit the author and state changes.',
      ),
      (
        what: 'UNESCO World Heritage List (CC BY-SA 4.0)',
        may:
            'Use, also commercially. Credit the source and state changes; share a changed version under the same license.',
      ),
      (what: 'Flags, flag-icons (MIT)', may: 'Use, also commercially. Keep the license.'),
      (what: 'Natural Earth, NASA SRTM', may: 'Free use.'),
      (what: 'State border and rivers (EuroGeographics)', may: 'Use on their terms, with credit.'),
      (
        what: 'Copernicus heights (Copernicus WorldDEM-30)',
        may:
            'Use on their terms, with credit. The organisations in charge of the Copernicus programme by law or by delegation do not incur any liability for any use of the Copernicus WorldDEM-30.',
      ),
      (what: 'Noto Sans Georgian font (OFL)', may: 'Use, also commercially. Do not sell the font on its own.'),
      (what: 'Roboto font (Apache 2.0)', may: 'Use, also commercially. Keep the license.'),
      (what: 'Cat animation (Lottie Simple License)', may: 'Use, also commercially, under the same license.'),
      (what: 'Software libraries', may: 'Each under its own license. The full list:'),
    ],
    earlierTitle: 'Earlier versions',
    earlier:
        'Every version and all code published before the license change stay under the MIT License, '
        'which also allows commercial use.',
    askTitle: 'Need permission, or not sure?',
    ask: 'Write to us: who you are, what you want to do and how money is involved.',
    binding: 'This is a short explanation. The full license text is what is legally binding.',
  ),
};

/// Who may do what with GeoClass, in plain words. The licences of other people's parts are one tap further.
class RightsPage extends StatelessWidget {
  final S s;
  const RightsPage({super.key, required this.s});

  @override
  Widget build(BuildContext context) {
    final t = rightsTexts[s.lang] ?? rightsTexts['en']!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    Widget title(String text) => Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Semantics(header: true, child: Text(text, style: theme.textTheme.titleMedium)),
    );

    Widget row(IconData icon, Color color, String text, {String? below}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(text, style: below == null ? null : const TextStyle(fontWeight: FontWeight.w600)),
                if (below != null) Text(below),
              ],
            ),
          ),
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: FittedBox(fit: BoxFit.scaleDown, child: Text(s['rights_title'])),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  margin: EdgeInsets.zero,
                  color: colors.primaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(t.main, style: theme.textTheme.titleMedium?.copyWith(color: colors.onPrimaryContainer)),
                  ),
                ),
                title(t.whoTitle),
                for (final w in t.who)
                  row(
                    w.free ? Icons.check_circle : Icons.mail_outline,
                    w.free ? colors.primary : colors.tertiary,
                    w.who,
                    below: w.may,
                  ),
                title(t.forbiddenTitle),
                for (final f in t.forbidden) row(Icons.block, colors.error, f),
                title(t.sharingTitle),
                for (final c in t.sharing) row(Icons.arrow_right, colors.onSurfaceVariant, c),
                title(t.changingTitle),
                for (final c in t.changing) row(Icons.arrow_right, colors.onSurfaceVariant, c),
                title(t.askTitle),
                Text(t.ask),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.mail_outline),
                  title: const Text(_contact),
                  onTap: () => launchUrl(Uri(scheme: 'mailto', path: _contact)),
                ),
                title(t.othersTitle),
                Text(t.othersAbout),
                for (final o in t.others) row(Icons.arrow_right, colors.onSurfaceVariant, o.what, below: o.may),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.description_outlined),
                  title: Text(s['licences_title']),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => LicencesPage(s: s))),
                ),
                title(t.earlierTitle),
                Text(t.earlier),
                const SizedBox(height: 24),
                Text(t.binding, style: theme.textTheme.bodySmall),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.gavel_outlined),
                  title: Text(s['licence_full']),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () =>
                      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => GeoClassLicencePage(s: s))),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
