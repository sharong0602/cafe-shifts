import React,{useState} from 'react';

const logo='https://static.wixstatic.com/media/473182_453d79bccd6949c29d156b24a128094c~mv2.png/v1/fill/w_440%2Ch_440%2Cal_c%2Cq_85%2Cenc_avif%2Cquality_auto/473182_453d79bccd6949c29d156b24a128094c~mv2.png';
const days=['ראשון','שני','שלישי','רביעי','חמישי','שישי','שבת'];
const staff={
  waiters:['נועה לוי','מאיה כהן','דניאל ישראלי'],
  hosts:['שירה אברהם','רוני מזרחי']
};
export default function SeparateLoginDemo(){
 const [entry,setEntry]=useState('');
 const [screen,setScreen]=useState('home');
 const [name,setName]=useState('');
 const [phone,setPhone]=useState('');
 const [password,setPassword]=useState('');
 const [tab,setTab]=useState('waiters');
 const [choices,setChoices]=useState({});
 const [saved,setSaved]=useState(false);
 const title=entry==='waiters'?'כניסת מלצרים':entry==='hosts'?'כניסת מארחת':'כניסת מנהלים';
 const reset=()=>{setScreen('home');setEntry('');setName('');setPhone('');setPassword('');};
 const start=(kind)=>{setEntry(kind);setScreen(kind==='manager'?'manager':'login');};
 return <div dir="rtl" style={{minHeight:'100vh',background:'#f7f5ee',color:'#3f4036',fontFamily:'Arial,sans-serif',padding:'24px 14px'}}>
  <style>{'.demo-wrap{max-width:470px;margin:auto}.demo-card{background:#fffdf8;border:1px solid #e8e0d4;border-radius:18px;padding:20px;margin:14px 0;box-shadow:0 4px 16px #5144380a}.demo-btn{width:100%;border:0;border-radius:12px;padding:15px;margin:7px 0;background:#527451;color:white;font-size:16px;font-weight:700;cursor:pointer}.demo-btn.alt{background:#fff;border:1px solid #789574;color:#527451}.demo-input{width:100%;box-sizing:border-box;border:1px solid #e8e0d4;border-radius:10px;padding:13px;margin:6px 0 12px;font-size:15px;background:white}.demo-day{display:flex;align-items:center;justify-content:space-between;gap:8px;padding:12px 0;border-bottom:1px solid #eee9df}.demo-day button{border:1px solid #e8e0d4;border-radius:8px;padding:7px 9px;background:white;color:#594437}.demo-day button.on{background:#e8efe5;border-color:#789574;color:#41664a;font-weight:bold}.demo-small{font-size:12px;color:#82796c}.demo-tag{background:#e8efe5;color:#41664a;border-radius:20px;padding:6px 10px;font-size:12px}'}</style>
  <div className="demo-wrap">
   <div style={{textAlign:'center',padding:'12px 0 18px'}}>
    <img src={logo} alt="קפה גן סיפור" style={{width:104,height:104,objectFit:'contain'}}/>
    <h1 style={{fontSize:25,margin:'8px 0 4px',color:'#594437'}}>הגשת משמרות</h1>
    <div className="demo-small">גרסת הדגמה · הנתונים כאן לדוגמה בלבד</div>
   </div>
   {screen==='home'&&<div className="demo-card">
    <h2 style={{marginTop:0,textAlign:'center'}}>לאן תרצו להיכנס?</h2>
    <button className="demo-btn" onClick={()=>start('waiters')}>כניסת מלצרים</button>
    <button className="demo-btn alt" onClick={()=>start('hosts')}>כניסת מארחת</button>
    <div style={{borderTop:'1px solid #eee9df',margin:'14px 0'}}/>
    <button className="demo-btn alt" onClick={()=>start('manager')}>🔒 כניסת מנהלים</button>
   </div>}
   {screen==='login'&&<div className="demo-card">
    <button onClick={reset} style={{border:0,background:'none',color:'#527451',fontWeight:700,cursor:'pointer'}}>← חזרה</button>
    <h2 style={{marginBottom:4}}>{title}</h2><p className="demo-small">אותו תהליך התחברות והגשת זמינות כמו במערכת הקיימת.</p>
    <label>שם מלא<input className="demo-input" value={name} onChange={e=>setName(e.target.value)} placeholder="שם ושם משפחה"/></label>
    <label>מספר טלפון<input className="demo-input" value={phone} onChange={e=>setPhone(e.target.value)} placeholder="05X-XXXXXXX"/></label>
    <label>סיסמה<input className="demo-input" type="password" value={password} onChange={e=>setPassword(e.target.value)} placeholder="הסיסמה האישית"/></label>
    <button className="demo-btn" onClick={()=>setScreen('availability')}>כניסה (הדגמה)</button>
    <p className="demo-small">לא מתבצעת התחברות אמיתית ולא נשמרים פרטים.</p>
   </div>}
   {screen==='availability'&&<div className="demo-card">
    <button onClick={reset} style={{border:0,background:'none',color:'#527451',fontWeight:700,cursor:'pointer'}}>← חזרה</button>
    <h2>הזמינות שלי</h2><p className="demo-small">{name||'עובד/ת לדוגמה'} · שבוע לדוגמה</p>
    {days.map((day,i)=><div className="demo-day" key={day}><b>{day}</b><div>{[['בוקר','morning'],['ערב','evening'],['פתוח','both'],['לא זמינה','off']].map(([label,value])=><button key={value} className={choices[i]===value?'on':''} onClick={()=>setChoices(o=>({...o,[i]:value}))}>{label}</button>)}</div></div>)}
    <label style={{display:'block',marginTop:14}}>הערות<textarea className="demo-input" rows="3" placeholder="הערות לשבוע..." /></label>
    <button className="demo-btn" onClick={()=>setSaved(true)}>שמירת זמינות (הדגמה)</button>
    {saved&&<p className="demo-tag">הזמינות נשמרה בהדגמה בלבד</p>}
   </div>}
   {screen==='manager'&&<div className="demo-card">
    <button onClick={reset} style={{border:0,background:'none',color:'#527451',fontWeight:700,cursor:'pointer'}}>← חזרה</button>
    <h2>כניסת מנהלים</h2><label>אימייל<input className="demo-input" placeholder="כתובת אימייל"/></label><label>סיסמה<input className="demo-input" type="password" placeholder="סיסמת מנהלת"/></label>
    <button className="demo-btn" onClick={()=>setScreen('overview')}>כניסה (הדגמה)</button>
   </div>}
   {screen==='overview'&&<div className="demo-card">
    <button onClick={reset} style={{border:0,background:'none',color:'#527451',fontWeight:700,cursor:'pointer'}}>← חזרה</button>
    <h2>סקירה שבועית</h2><p className="demo-small">תצוגת מנהלים · שתי הקבוצות יחד</p>
    <div style={{display:'flex',gap:8,margin:'12px 0'}}>{[['waiters','מלצרים'],['hosts','מארחות']].map(([key,label])=><button key={key} className={'demo-btn '+(tab===key?'':'alt')} style={{margin:0}} onClick={()=>setTab(key)}>{label}</button>)}</div>
    <div className="demo-tag">{tab==='waiters'?'קבוצת המלצרים':'קבוצת המארחות'}</div>
    {staff[tab].map(person=><div className="demo-day" key={person}><b>{person}</b><span className="demo-small">הגיש/ה זמינות</span></div>)}
    <p className="demo-small">במערכת המלאה המנהלים יוכלו לעבור בין הקבוצות ולצפות בהגשות ובסידור.</p>
   </div>}
   <div style={{textAlign:'center',marginTop:22}}><span className="demo-small">הדגמה בלבד · האתר הפעיל והנתונים האמיתיים לא שונו</span></div>
  </div>
 </div>;
}
