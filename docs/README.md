# GitHub + Vercel + Supabase လမ်းညွှန်

## ၁။ Supabase (တစ်ကြိမ်ပဲလုပ်ရ)
1. https://supabase.com မှာ project အသစ်ဖွင့်ပါ (Free)။
2. **SQL Editor → New query** မှာ `docs/setup.sql` ထဲက စာအားလုံးကိုကူးပြီး **Run** နှိပ်ပါ။
3. **Authentication → Users → Add user** မှာ သင့် admin account ကို Email/Password နဲ့ ဖန်တီးပါ။ **Auto Confirm User** ကို အမှန်ခြစ်ပါ။ **ပထမဆုံးဖန်တီးတဲ့ account က admin ဖြစ်ပါတယ်။**
4. **Project Settings → API** မှာ **Project URL** နဲ့ **anon public key** ကို ကူးပါ။

## ၂။ `public/config.js` ကို ဖြည့်ပါ (တစ်ကြိမ်ပဲ)
`config.js` ကို Notepad နဲ့ဖွင့်ပြီး ကိုးကားထဲမှာ အစားထိုးပါ။
```js
window.APP_CONFIG = {
  SUPABASE_URL: "https://xxxxxxxx.supabase.co",
  SUPABASE_KEY: "eyJ... (anon public key)"
};
```
`service_role` key ကို ဘယ်တော့မှ မထည့်ပါနဲ့။ ဒီဖိုင်ကို တစ်ကြိမ်ဖြည့်ထားရင် နောက်ပိုင်း `index.html` ကိုပဲ အစားထိုးရုံပါ။ Key ပြန်ဖြည့်စရာမလိုပါဘူး။

## ၃။ GitHub ပေါ်တင်ခြင်း
1. https://github.com မှာ **New repository** ကိုနှိပ်ပါ။ နာမည်ပေးပြီး **Private** ရွေးကာ **Create repository**။
2. **uploading an existing file** ကိုနှိပ်ပါ။
3. ZIP ကို unzip လုပ်ပြီး **အထဲက ဖိုင်/folder အားလုံး** (`public`၊ `docs`၊ `vercel.json`၊ `README.md`၊ `.gitignore`) ကို ဆွဲထည့်ပါ။ Folder ဖွဲ့စည်းပုံ ပြတ်မသွားရအောင် `public` folder ကို folder အဖြစ်ပဲ ဆွဲထည့်ပါ။
4. **Commit changes** ကိုနှိပ်ပါ။

## ၄။ Vercel နဲ့ ချိတ်ခြင်း
1. https://vercel.com မှာ **GitHub account နဲ့ Sign in** လုပ်ပါ။
2. **Add New… → Project** → ခုနက repo ကို **Import**။
3. **Framework Preset = Other**။ Build Command၊ Output Directory၊ Install Command ကို **ဗလာထားပါ** (`vercel.json` က `public` ကိုပြောပြီးသားပါ)။
4. **Deploy**။ `xxxx.vercel.app` လင့်ခ်ရပါမယ်။
5. Supabase **Authentication → URL Configuration → Site URL** ကို အဲဒီလင့်နဲ့ ပြောင်းပါ။

## ၅။ နောက်ပိုင်း Update လုပ်ပုံ
GitHub repo ထဲက `public/index.html` ကို အသစ်နဲ့ အစားထိုး (**Add file → Upload files** သို့ ✏️ Edit) ပြီး **Commit**။ Vercel က အလိုအလျောက် ပြန်တင်ပါတယ်။ ပြီးရင် Browser မှာ Hard refresh (`Ctrl+Shift+R`)။

## ၆။ ပထမဆုံး ဝင်ပြီးရင်
Admin Email/Password နဲ့ဝင်ပါ။ **Setting → Data & Backup → Shared Database → "ဤစက်၏ ဒေတာကို တင်၍ စတင်မည်"** ကိုနှိပ်ပါ။ ဝန်ထမ်းတွေက Login စာမျက်နှာက "Account အသစ်တောင်းဆိုမည်" နဲ့ တောင်းပြီး Admin က **Setting → Users** မှာ Role ပေးရပါတယ်။

## Logo ပြောင်းချင်ရင်
`public/logo.svg` ကို အစားထိုးရုံနဲ့ မရပါဘူး။ Login ပေါ်က logo က `index.html` ထဲမှာ ထည့်ပြီးသား (embed) ပါ။ Logo အသစ်လိုရင် ကျွန်တော့်ကို ပြန်ပို့ပါ။ Browser tab icon ကိုတော့ `public/icon-512.png` ကို အစားထိုးလို့ရပါတယ်။

## ပြဿနာရှာဖွေခြင်း
| ပေါ်တဲ့စာ | ဖြေရှင်းနည်း |
|---|---|
| `Project URL / anon key are not set` | `public/config.js` ကို မဖြည့်ရသေးဘူး၊ (သို့) GitHub ကို ပြန်မတင်ရသေးဘူး |
| `Email not confirmed` | Supabase SQL: `update auth.users set email_confirmed_at=now() where email='you@example.com';` |
| `Waiting for admin approval` | Admin က Setting → Users မှာ Role ပေးရမယ် |
| `No profile found` | `setup.sql` မ run ခင် user ဆောက်ထားတာ။ README ထဲက insert SQL နဲ့ admin ပြန်ပေးပါ |
| လင့်ခ်ဖွင့်တာ 404 | `public/index.html` ရှိမရှိ၊ Vercel မှာ Framework Preset = Other ဖြစ်မဖြစ် စစ်ပါ |

## Warehouse (ဂိုဒေါင်) - အဆင့် ၁
**လိပ်စာ:** `https://သင့်လင့်/warehouse/` (Service စနစ်ရဲ့ ခေါင်းစီးက **🏭 Warehouse** ခလုတ်ကနေလည်း ဝင်လို့ရပါတယ်)။ Login တူတူပါ။

**Supabase မှာ run ရမယ့် SQL (အစဉ်လိုက်၊ တစ်ကြိမ်စီ)**
1. `docs/setup.sql` (ဒါကို အရင်က run ပြီးသားဆိုရင် ထပ်မလိုပါ)
2. `docs/warehouse_phase1.sql` - ဂိုဒေါင်ဇယားများ၊ ခွင့်ပြုချက်၊ stock တွက်ချက်ပုံ
3. `docs/warehouse_selftest.sql` - စမ်းသပ်စစ်ဆေးမှု။ **အဆုံးမှာ error တစ်ခုပေါ်တာ ပုံမှန်ပါ။** အဲဒီ error ထဲက `SELFTEST REPORT` ကို ဖတ်ပါ။ အကုန် `PASS` ဖြစ်ရမယ်၊ ဒေတာအားလုံး ပြန်ဖျက်ပြီးသားပါ။ `FAIL` ပါရင် ကျွန်တော့်ကို ပြပါ။

**ပထမဆုံး သုံးပုံ**
1. **Settings** မှာ Store တွေ (၃-၄ ခု) ထည့်ပါ။ ဝန်ထမ်းကို Store ခွင့်ပြုချက်ပေးပါ (admin သာ)။
2. **Items** မှာ ပစ္စည်းထည့်ပါ။ Category ကို ရိုက်ထည့်ရင် မရှိတာဆိုရင် အသစ်ဖန်တီးပြီး ချက်ချင်းချိတ်ပါတယ်။
3. **Opening Stock** မှာ အစပိုင်းလက်ကျန်ကို Store တစ်ခုချင်း ထည့်ပါ။ (Serial ပစ္စည်းဆိုရင် Serial တွေ တစ်ကြောင်းတစ်ခုရိုက်)
4. **Inventory** မှာ Store အလိုက်နဲ့ Total ကို ချက်ချင်းကြည့်ပါ။
