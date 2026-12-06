import 'package:flutter/material.dart';

class LanguageScope extends InheritedWidget {
  const LanguageScope({
    super.key,
    required this.language,
    required super.child,
  });
  final String language;
  @override
  bool updateShouldNotify(LanguageScope oldWidget) =>
      language != oldWidget.language;
}

const translations = <String, List<String>>{
  'Today': ['இன்று', 'Innikku'],
  'This month': ['இந்த மாதம்', 'Indha maasam'],
  'Yesterday': ['நேற்று', 'Nethu'],
  'Daily limit': ['தினசரி வரம்பு', 'Daily limit'],
  'Monthly limit': ['மாத வரம்பு', 'Monthly limit'],
  'Remaining today': ['இன்றைய மீதம்', 'Innikku meedhi'],
  'Remaining month': ['மாத மீதம்', 'Maasa meedhi'],
  'Recommended / day': ['பரிந்துரை / நாள்', 'Daily recommendation'],
  'Average / day': ['சராசரி / நாள்', 'Daily average'],
  'Transactions today': ['இன்றைய பரிவர்த்தனைகள்', 'Innikku transactions'],
  'Pending approvals': ['ஒப்புதலுக்குக் காத்திருப்பு', 'Approval pending'],
  'Month-end estimate': ['மாத இறுதி மதிப்பீடு', 'Maasa mudivu estimate'],
  'Unused budget': ['பயன்படுத்தாத பட்ஜெட்', 'Budget meedhi'],
  'Previous month': ['கடந்த மாதம்', 'Pona maasam'],
  'Monthly income': ['மாத வருமானம்', 'Maasa varumaanam'],
  'Net cash flow': ['நிகர பணப்புழக்கம்', 'Net cash flow'],
  'Savings rate': ['சேமிப்பு விகிதம்', 'Savings rate'],
  'Monthly budget utilization': ['மாத பட்ஜெட் பயன்பாடு', 'Maasa budget usage'],
  'Daily spending by category': [
    'வகைவாரியான தினசரி செலவு',
    'Category-wise daily selavu',
  ],
  'Monthly category breakdown': ['மாத வகைவாரி செலவு', 'Maasa category selavu'],
  'Cumulative spending': ['மொத்தமாகும் செலவு', 'Total aagura selavu'],
  'Spending calendar': ['செலவு நாட்காட்டி', 'Selavu calendar'],
  'Daily financial advice': ['இன்றைய நிதி ஆலோசனை', 'Innikku money tip'],
  'Savings goals': ['சேமிப்பு இலக்குகள்', 'Savings goals'],
  'Subscriptions': ['சந்தாக்கள்', 'Subscriptions'],
  'Reports': ['அறிக்கைகள்', 'Reports'],
  'Challenges': ['சவால்கள்', 'Challenges'],
  'Purchase tools': ['கொள்முதல் கருவிகள்', 'Purchase tools'],
  'Transactions': ['பரிவர்த்தனைகள்', 'Selavugal'],
  'Budgets': ['பட்ஜெட்', 'Budgets'],
  'Settings': ['அமைப்புகள்', 'Settings'],
  'Clear filters': ['வடிப்பான்களை நீக்கு', 'Filters clear pannu'],
  'Add transaction': ['பரிவர்த்தனை சேர்', 'Transaction add pannu'],
  'Edit transaction': ['பரிவர்த்தனையைத் திருத்து', 'Transaction edit pannu'],
  'Save transaction': ['பரிவர்த்தனையைச் சேமி', 'Transaction save pannu'],
  'Saving…': ['சேமிக்கிறது…', 'Save aagudhu…'],
  'Amount': ['தொகை', 'Amount'],
  'Transaction type': ['பரிவர்த்தனை வகை', 'Transaction type'],
  'Category': ['வகை', 'Category'],
  'Merchant / payer': ['வணிகர் / செலுத்துபவர்', 'Merchant / payer'],
  'Description': ['விவரம்', 'Description'],
  'Payment method': ['பணம் செலுத்தும் முறை', 'Payment method'],
  'Essential spending': ['அத்தியாவசிய செலவு', 'Essential selavu'],
  'Recurring payment': ['தொடர் கட்டணம்', 'Recurring payment'],
  'More details': ['கூடுதல் விவரங்கள்', 'More details'],
  'Subcategory': ['துணைவகை', 'Subcategory'],
  'Transaction reference': ['பரிவர்த்தனைக் குறிப்பு', 'Transaction reference'],
  'Tags, separated by commas': [
    'குறிச்சொற்கள் (கமாவால் பிரிக்கவும்)',
    'Tags, comma-la separate pannu',
  ],
  'Food and Dining': ['உணவு', 'Saapadu'],
  'Groceries': ['மளிகை', 'Maligai'],
  'Tea and Snacks': ['தேநீர் மற்றும் சிற்றுண்டி', 'Tea & snacks'],
  'Transportation': ['போக்குவரத்து', 'Pokkkuvarathu'],
  'Fuel': ['எரிபொருள்', 'Fuel'],
  'Shopping': ['பொருட்கள் வாங்குதல்', 'Shopping'],
  'Rent': ['வாடகை', 'Vaadagai'],
  'Electricity': ['மின்சாரம்', 'Current bill'],
  'Internet and Mobile': ['இணையம் மற்றும் கைபேசி', 'Internet & mobile'],
  'Entertainment': ['பொழுதுபோக்கு', 'Entertainment'],
  'Health': ['உடல்நலம்', 'Health'],
  'Education': ['கல்வி', 'Padippu'],
  'Family': ['குடும்பம்', 'Kudumbam'],
  'Travel': ['பயணம்', 'Travel'],
  'EMI and Loans': ['தவணை மற்றும் கடன்', 'EMI & loan'],
  'Insurance': ['காப்பீடு', 'Insurance'],
  'Personal Care': ['தனிப்பட்ட பராமரிப்பு', 'Self care'],
  'Gifts': ['பரிசுகள்', 'Gifts'],
  'Investments': ['முதலீடுகள்', 'Investments'],
  'Others': ['மற்றவை', 'Mathavai'],
  'Salary': ['சம்பளம்', 'Sambalam'],
  'Freelancing': ['தனிப்பணி', 'Freelancing'],
  'Bonus': ['ஊக்கத்தொகை', 'Bonus'],
  'Interest': ['வட்டி', 'Vatti'],
  'Other income': ['பிற வருமானம்', 'Other income'],
  'Log Expense': ['செலவை பதிவு செய்', 'Selavu log pannu'],
  'Edit & Log': ['திருத்திப் பதிவு செய்', 'Edit & log'],
  'Reject': ['நிராகரி', 'Reject'],
  'Review Later': ['பிறகு பரிசீலி', 'Appuram paaru'],
  'Restore': ['மீட்டமை', 'Restore'],
  'Select all': ['அனைத்தையும் தேர்ந்தெடு', 'Ellam select pannu'],
  'Approve selected': ['தேர்ந்ததை ஒப்புக்கொள்', 'Selected approve'],
  'Reject selected': ['தேர்ந்ததை நிராகரி', 'Selected reject'],
  'Keep separate': ['தனியாக வை', 'Separate-aa vai'],
  'Merge with existing': ['ஏற்கனவே உள்ளதுடன் இணை', 'Existing-oda merge'],
  'Recommended daily spending': [
    'பரிந்துரைக்கப்படும் தினசரி செலவு',
    'Daily recommended selavu',
  ],
  'Weekday limit': ['வாரநாள் வரம்பு', 'Weekday limit'],
  'Weekend limit': ['வார இறுதி வரம்பு', 'Weekend limit'],
  'Notification thresholds': ['அறிவிப்பு அளவுகள்', 'Alert percentages'],
  'Set limit': ['வரம்பை அமை', 'Limit set pannu'],
  'Category monthly limits': ['வகைவாரி மாத வரம்புகள்', 'Category maasa limits'],
  'Individual month overrides': [
    'குறிப்பிட்ட மாத பட்ஜெட்கள்',
    'Custom maasa budgets',
  ],
  'Add month override': ['மாத பட்ஜெட்டைச் சேர்', 'Maasa budget add pannu'],
  'Spending insights': ['செலவு நுண்ணறிவு', 'Selavu insights'],
  'Explore interactive analytics': ['விளக்கப்படங்களை ஆராய்', 'Charts paaru'],
  'Financial reports': ['நிதி அறிக்கைகள்', 'Financial reports'],
  'Daily': ['தினசரி', 'Daily'],
  'Weekly': ['வாராந்திர', 'Weekly'],
  'Monthly': ['மாதாந்திர', 'Monthly'],
  'Total income': ['மொத்த வருமானம்', 'Total income'],
  'Total spending': ['மொத்த செலவு', 'Total selavu'],
  'Non-essential spending': ['அத்தியாவசியமற்ற செலவு', 'Non-essential selavu'],
  'Budget': ['பட்ஜெட்', 'Budget'],
  'Remaining budget': ['மீதமுள்ள பட்ஜெட்', 'Meedhi budget'],
  'Largest expense': ['மிகப்பெரிய செலவு', 'Periya selavu'],
  'Most frequent merchant': ['அதிகம் பயன்படுத்திய வணிகர்', 'Frequent merchant'],
  'Category breakdown': ['வகைவாரி விவரம்', 'Category breakdown'],
  'Export PDF': ['PDF ஏற்றுமதி', 'PDF export'],
  'Export CSV': ['CSV ஏற்றுமதி', 'CSV export'],
  'Contribute': ['பங்களி', 'Contribute'],
  'Edit': ['திருத்து', 'Edit'],
  'Archive': ['காப்பகப்படுத்து', 'Archive'],
  'Goal complete!': ['இலக்கு நிறைவு!', 'Goal complete!'],
  'Celebrate': ['கொண்டாடு', 'Celebrate'],
  'Monthly recurring cost': ['மாத தொடர் செலவு', 'Maasa recurring cost'],
  'Annual recurring cost': ['ஆண்டு தொடர் செலவு', 'Varusha recurring cost'],
  'Confirm payment': ['கட்டணத்தை உறுதிசெய்', 'Payment confirm pannu'],
  'Can I afford it?': ['இதை வாங்க முடியுமா?', 'Vaanga mudiyuma?'],
  '24-hour purchase cooldown': ['24 மணி நேர காத்திருப்பு', '24-hour wait'],
  'Financial discipline score': [
    'நிதிக் கட்டுப்பாட்டு மதிப்பெண்',
    'Discipline score',
  ],
  'Budget streak': ['தொடர் பட்ஜெட் நாட்கள்', 'Budget streak'],
  'Appearance': ['தோற்றம்', 'Theme'],
  'Language': ['மொழி', 'Language'],
  'Biometric lock': ['உயிரியல் பூட்டு', 'Biometric lock'],
  'Notification settings': ['அறிவிப்பு அமைப்புகள்', 'Notification settings'],
  'Enable notifications': ['அறிவிப்புகளை இயக்கு', 'Notifications on'],
  'Personality': ['பாணி', 'Personality'],
  'Hide sensitive notification content': [
    'அறிவிப்பில் நிதித் தகவலை மறை',
    'Notification details hide pannu',
  ],
  'Manage categories': ['வகைகளை நிர்வகி', 'Categories manage pannu'],
  'Privacy': ['தனியுரிமை', 'Privacy'],
  'Delete local data': ['உள்ளூர் தரவை நீக்கு', 'Local data delete'],
  'Restore JSON backup': [
    'JSON காப்புப்பிரதியை மீட்டமை',
    'JSON backup restore',
  ],
  'Connect Google for Sheets': [
    'Sheets-க்கு Google இணை',
    'Google connect pannu',
  ],
  'Create expense spreadsheet': [
    'செலவுத் தாளை உருவாக்கு',
    'Expense sheet create pannu',
  ],
  'Synchronize now': ['இப்போது ஒத்திசை', 'Ippo sync pannu'],
  'Restore & reconcile': ['மீட்டமைத்து சரிபார்', 'Restore & check'],
  'Open spreadsheet': ['விரிதாளைத் திற', 'Sheet open pannu'],
  'Detect and review': ['கண்டறிந்து பரிசீலி', 'Detect & review'],
  'Import historical SMS': ['பழைய SMS இறக்குமதி', 'Old SMS import'],
  'Disable SMS detection': ['SMS கண்டறிதலை நிறுத்து', 'SMS detection off'],
  'Cancel': ['ரத்து', 'Cancel'],
  'Confirm': ['உறுதிசெய்', 'Confirm'],
  'Save': ['சேமி', 'Save'],
  'Done': ['முடிந்தது', 'Done'],
  'None': ['இல்லை', 'Illai'],
  'Yes': ['ஆம்', 'Aama'],
  'No': ['இல்லை', 'Illai'],
  'Retry': ['மீண்டும் முயற்சி', 'Retry'],
};
String tr(BuildContext context, String value) {
  final language = context
      .dependOnInheritedWidgetOfExactType<LanguageScope>()
      ?.language;
  final row = translations[value];
  return row == null || language == 'English' || language == null
      ? value
      : row[language == 'Tamil' ? 0 : 1];
}

class AppText extends StatelessWidget {
  const AppText(
    this.data, {
    super.key,
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
    this.softWrap,
  });
  final String data;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;
  final bool? softWrap;
  @override
  Widget build(BuildContext context) => Text(
    tr(context, data),
    style: style,
    textAlign: textAlign,
    maxLines: maxLines,
    overflow: overflow,
    softWrap: softWrap,
  );
}
