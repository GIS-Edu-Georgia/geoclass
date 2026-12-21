# მასწავლებლისთვის წერილების გაგზავნა Gmail-ით: ერთჯერადი მომართვა

მასწავლებლების გვერდზე ღილაკი „ელფოსტით გაგზავნა“ წერილს aigroegsig@gmail.com-იდან აგზავნის (`worker/src/mail.ts`). ამისთვის სერვერს Google-ის ნებართვა სჭირდება. ნებართვა მხოლოდ **გაგზავნას** იძლევა (`gmail.send`): სერვერი ფოსტას ვერ წაიკითხავს და ვერ წაშლის.

ნებართვის მიცემას დაახლოებით 15 წუთი სჭირდება და ერთხელ კეთდება. Google-ში ყველა ნაბიჯი შენ უნდა გააკეთო, ჩემი ჩარევის გარეშე.

## 1. Google Cloud-ის პროექტი
1. გახსენი https://console.cloud.google.com და შედი aigroegsig@gmail.com-ით.
2. ზემოთ, პროექტის სიაში, აირჩიე „New project“. სახელი: `geoclass-mail`.
3. „APIs & Services“ → „Library“-ში მოძებნე **Gmail API** და დააჭირე „Enable“-ს.

## 2. თანხმობის ეკრანი (OAuth consent screen)
1. გადადი „APIs & Services“ → „OAuth consent screen“-ზე (ან „Google Auth Platform“-ზე).
2. User type: **External**. App name: `GeoClass`. Support email და developer email: aigroegsig@gmail.com.
3. Scopes-ში დაამატე მხოლოდ `https://www.googleapis.com/auth/gmail.send`.
4. „Audience“ / „Publishing status“-ში დააჭირე **„Publish app“**-ს, რომ მდგომარეობა გახდეს „In production“.
   „Testing“ მდგომარეობაში ნებართვა 7 დღეში იწურება. Google-ის შემოწმება (verification) საჭირო არ არის: აპს მხოლოდ შენ იყენებ.

## 3. OAuth კლიენტი
1. „APIs & Services“ → „Credentials“ → „Create credentials“ → „OAuth client ID“.
2. Application type: **Desktop app**. სახელი: `geoclass-worker`.
3. ფანჯარაში გამოჩნდება Client ID და Client secret. ეს ფანჯარა **ღიად დატოვე**. ნურსად ჩაწერ და ნურც ჩატში გამომიგზავნი.

## 4. ნებართვის ჩაწერა Cloudflare-ში
ტერმინალში, პროექტის `worker` საქაღალდიდან, გაუშვი:

```bash
npm run gmail:auth
```

1. სკრიპტი ჯერ Client ID-ს და შემდეგ Client secret-ს ითხოვს. ორივე ჩასვი. აკრეფილი ტექსტი ეკრანზე არ ჩანს.
2. სკრიპტი ბმულს აჩვენებს. გახსენი ის ბრაუზერში და შედი aigroegsig@gmail.com-ით.
3. Google გაჩვენებს „Google hasn't verified this app“. ეს შენივე აპია: დააჭირე „Advanced“ → „Go to GeoClass (unsafe)“.
4. დაადასტურე „Send email on your behalf“.
5. ტერმინალში დაიწერება „მზადაა“. სამი საიდუმლო (GMAIL_CLIENT_ID, GMAIL_CLIENT_SECRET, GMAIL_REFRESH_TOKEN) Cloudflare-ში ჩაიწერა და მათი მნიშვნელობები არსად გამოჩნდა.

## თუ რამე მოხდა
- **ნებართვის გაუქმება:** https://myaccount.google.com/permissions → GeoClass → „Remove access“. ამის შემდეგ აპი იტყვის: „Gmail-ის ნებართვა გაუქმდა“. ხელახლა რომ ჩართო, გაიმეორე მე-4 ნაბიჯი.
- **Gmail-ის პაროლის შეცვლა:** ამ ნებართვას არ აუქმებს.
- **ლიმიტი:** სერვერი წუთში მაქსიმუმ 10 წერილს აგზავნის. Gmail-ის საკუთარი დღიური ლიმიტი დაახლოებით 500 წერილია.
