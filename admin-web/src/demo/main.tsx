import { StrictMode, useState } from 'react'
import { createRoot } from 'react-dom/client'
import { Building2, X, Search, LogOut } from 'lucide-react'
import { initialRooms, roomLabel, filterRooms, saveRoom } from './data'
import type { Room } from './data'
import './demo.css'
function App(){
 const [rooms,setRooms]=useState(initialRooms)
 const [query,setQuery]=useState(''),[building,setBuilding]=useState(''),[floor,setFloor]=useState(''),[status,setStatus]=useState('')
 const [draft,setDraft]=useState<Room|null>(null)
 const [error,setError]=useState(''),[notice,setNotice]=useState(''),[fail,setFail]=useState(false)
 const shown=filterRooms(rooms,query,building,floor,status)
 const buildings=[...new Set(rooms.map(r=>r.building))].sort()
 const close=()=>{setDraft(null);setError('');setFail(false)}
 return <div className="shell">
 <aside><div className="brand">AITU / BOOKING<small>ADMIN WEB</small></div><div className="navlabel">УПРАВЛЕНИЕ</div>
 <nav><button className="active"><Building2 size={18}/>Аудитории</button></nav>
 <div className="account"><div className="avatar">A</div><div>Администратор<small>Демо-профиль</small></div></div><a className="logout" href="/"><LogOut size={16}/>К реальному входу</a></aside>
 <main><header><div><h1>Аудитории</h1><p>Управление корпусами, этажами и аудиториями</p></div><span className="demoBadge">Демо-данные · без API</span></header>
 {notice&&<div className="notice" role="status">{notice}</div>}
 <div className="stats"><Stat title="Всего аудиторий" value={rooms.length}/><Stat title="Доступны" value={rooms.filter(r=>r.available).length}/><Stat title="Недоступны" value={rooms.filter(r=>!r.available).length}/></div>
 <section className="panel"><h2>Список аудиторий</h2><div className="filters"><label className="search"><Search size={17}/><input aria-label="Поиск аудитории" placeholder="Поиск по номеру аудитории" value={query} onChange={e=>setQuery(e.target.value)}/></label>
 <select aria-label="Корпус" value={building} onChange={e=>setBuilding(e.target.value)}><option value="">Все корпуса</option>{buildings.map(b=><option key={b}>{b}</option>)}</select>
 <select aria-label="Этаж" value={floor} onChange={e=>setFloor(e.target.value)}><option value="">Все этажи</option>{[...new Set(rooms.map(r=>r.floor))].sort((a,b)=>a-b).map(f=><option key={f} value={f}>{f} этаж</option>)}</select>
 <select aria-label="Статус" value={status} onChange={e=>setStatus(e.target.value)}><option value="">Все статусы</option><option value="available">Доступна</option><option value="unavailable">Недоступна</option></select></div>
 <div className="tablewrap"><table><thead><tr><th>Аудитория</th><th>Корпус</th><th>Этаж</th><th>Мест</th><th>Тип</th><th>Статус</th><th/></tr></thead><tbody>{shown.map(r=><tr key={r.id}><td><strong>{roomLabel(r)}</strong></td><td>{r.building}</td><td>{r.floor} этаж</td><td>{r.capacity}</td><td>{r.type}</td><td><span className={'pill '+(r.available?'green':'amber')}>{r.available?'Доступна':'Недоступна'}</span></td><td><button onClick={()=>{setDraft({...r});setError('');setFail(false);setNotice('')}}>Изменить</button></td></tr>)}</tbody></table></div>{!shown.length&&<p className="empty">По заданным фильтрам ничего не найдено.</p>}<div className="tablefoot">Показано {shown.length} из {rooms.length} аудиторий</div></section>
 </main>
 {draft&&<div className="overlay" onClick={close}><section className="drawer" role="dialog" aria-modal="true" aria-label="Редактирование аудитории" onClick={e=>e.stopPropagation()}><div className="panelhead"><h2>Редактирование</h2><button aria-label="Закрыть" onClick={close}><X size={19}/></button></div>
 <form onSubmit={e=>{e.preventDefault();try{setRooms(saveRoom(rooms,draft,fail));close();setNotice('Изменения сохранены в демо-сессии.')}catch(err){setError(err instanceof Error?err.message:'Ошибка сохранения')}}}>
 <label>Номер аудитории<input value={draft.number} onChange={e=>setDraft({...draft,number:e.target.value})}/></label>
 <label>Корпус<select value={draft.building} onChange={e=>setDraft({...draft,building:e.target.value})}>{buildings.map(b=><option key={b}>{b}</option>)}</select></label>
 <div className="formrow"><label>Этаж<input type="number" value={draft.floor} onChange={e=>setDraft({...draft,floor:Number(e.target.value)})}/></label><label>Вместимость<input type="number" value={draft.capacity} onChange={e=>setDraft({...draft,capacity:Number(e.target.value)})}/></label></div>
 <label>Тип<select value={draft.type} onChange={e=>setDraft({...draft,type:e.target.value})}><option>Учебная</option><option>Лаборатория</option></select></label>
 <label>Статус<select value={draft.available?'yes':'no'} onChange={e=>setDraft({...draft,available:e.target.value==='yes'})}><option value="yes">Доступна</option><option value="no">Недоступна</option></select></label>
 <label className="checkbox"><input type="checkbox" checked={fail} onChange={e=>setFail(e.target.checked)}/> Симулировать ошибку сохранения</label>{error&&<p className="error" role="alert">{error}</p>}<div className="actions"><button type="button" onClick={close}>Отмена</button><button type="submit" className="primary">Сохранить</button></div></form>
 </section></div>}
 </div>
}
function Stat({title,value}:{title:string;value:number}){return <div className="stat"><p>{title}</p><strong>{value}</strong></div>}
createRoot(document.getElementById('root')!).render(<StrictMode><App/></StrictMode>)
