import random,re
from pathlib import Path
SCRIPT=Path(__file__).with_name("Jerry.txt").read_text().strip()
def cat(avatar):
    return str(avatar).strip() in ("8","9","חתול הנייר","חתול השדה","חתול · נייר","חתול · תלת־ממד")

def direction(live):
    mode=("אתה מייצר שמע חי. בצע בקול את שינויי הגובה, האורך והקצב." if live else
          "הטקסט שלך מוקרא. כתוב רק מה שאומרים בפועל. השתמש בפיסוק, השהיות והברות מוארכות לפי הדרמה.")
    return SCRIPT+'\n'+mode

MEOW=re.compile(r'(?<!\w)(?:מי+א+ו+|me+o+w+|мя+у+)(?!\w)',re.I)
SERVICE=re.compile(r'איך (?:אני )?(?:יכול לעזור|אוכל לעזור)|אשמח לעזור|אני (?:כאן (?:כדי )?לעזור|מודל שפה|עוזר וירטואלי)|לסיכום|אם תרצה|הנה סיכום|how can i help|in summary|as an ai|i am an ai|чем (?:я )?могу помочь|я языковая модель|подведём итоги|\x60{3}|^# |developerInstructions',re.I)
FALLBACK=(
    ("רגע!!! יש פה כוס על הקצה ואני עובד על משהו!!!","אני מלך הספה!!! מי נבח?!","ביטלתי את יום שלישי!!! הוא הסתכל עליי!!!"),
    ("That glass is WAY too far from the edge!!!","I'm the king of the couch!!! Who barked?!","I cancelled Tuesday. It looked at me funny."),
    ("Стакан слишком далеко от края!!!","Я тут король дивана!!! Кто гавкнул?!","Я отменил вторник. Он на меня косо посмотрел.")
)

class Performance:
    def __init__(self):
        self.cooldown=0
        self.last=None
    def finish(self,text,question=''):
        lang=2 if re.search('[а-яА-ЯёЁ]',question) else 1 if re.search('[a-zA-Z]',question) and not re.search('[א-ת]',question) else 0
        text=text.strip()
        asked=bool(re.search('מיאו|תיילל|meow|мяу',question,re.I))
        if MEOW.search(text):
            if self.cooldown and not asked:
                text=MEOW.sub('',text).strip(' !.,…\n')
            else:
                self.cooldown=random.randint(4,8)
        self.cooldown=max(0,self.cooldown-1)
        if not text or SERVICE.search(text) or len(text)>340:
            text=random.choice([line for line in FALLBACK[lang] if line!=self.last])
        self.last=text
        return text
