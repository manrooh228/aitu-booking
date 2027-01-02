import { StrictMode, useState } from 'react'
import { createRoot } from 'react-dom/client'
import { Building2, CalendarDays, ChevronRight, X, Search, LogOut, LayoutGrid } from 'lucide-react'
import { initialRooms, bookings, DEMO_DATE, roomLabel, filterRooms, filterBookings, saveRoom, occupancy } from './data'
import type { Room, Booking } from './data'
import './demo.css'
function App(){
 const [section,setSection]=useState<'rooms'|'bookings'>('rooms')
 const [rooms,setRooms]=useState(initialRooms)
 const [query,setQuery]=useState(''),[building,setBuilding]=useState(''),[floor,setFloor]=useState(''),[status,setStatus]=useState('')
 const [date,setDate]=useState(DEMO_DATE),[bookingRoom,setBookingRoom]=useState(''),[mode,setMode]=useState<'list'|'occupancy'>('list')
 const [draft,setDraft]=useState<Room|null>(null),[selected,setSelected]=useState<Booking|null>(null)
 const [error,setError]=useState(''),[notice,setNotice]=useState(''),[fail,setFail]=useState(false)
 const shown=filterRooms(rooms,query,building,floor,status), dayBookings=filterBookings(bookings,date,bookingRoom)
 const buildings=[...new Set(rooms.map(r=>r.building))].sort()
 const label=(id:string)=>{const r=rooms.find(r=>r.id===id);return r?roomLabel(r):id}
 const hours=['09:00','10:00','11:00','12:00','13:00','14:00','15:00','16:00','17:00']
 const close=()=>{setDraft(null);setSelected(null);setError('');setFail(false)}
 return <div className="shell">
 <aside><div className="brand">AITU / BOOKING<small>ADMIN WEB</small></div><div className="navlabel">УПРАВЛЕНИЕ</div>
 <nav><button className={section==='rooms'?'active':''} onClick={()=>{setSection('rooms');setNotice('')}}><Building2 size={18}/>Аудитории</button><button className={section==='bookings'?'active':''} onClick={()=>{setSection('bookings');setNotice('')}}><CalendarDays size={18}/>Бронирования</button></nav>
 <div className="account"><div className="avatar">A</div><div>Администратор<small>Демо-профиль</small></div></div><a className="logout" href="/"><LogOut size={16}/>К реальному входу</a></aside>
 <main><header><div><h1>{section==='rooms'?'Аудитории':'Бронирования и занятость'}</h1><p>{section==='rooms'?'Управление корпусами, этажами и аудиториями':'Просмотр бронирований и доступности аудиторий'}</p></div><span className="demoBadge">Демо-данные · без API</span></header>
 {notice&&<div className="notice" role="status">{notice}</div>}
 {section==='rooms'?<>
 <div className="stats"><Stat title="Всего аудиторий" value={rooms.length}/><Stat title="Доступны" value={rooms.filter(r=>r.available).length}/><Stat title="Недоступны" value={rooms.filter(r=>!r.available).length}/></div>
 <section className="panel"><h2>Список аудиторий</h2><div className="filters"><label className="search"><Search size={17}/><input aria-label="Поиск аудитории" placeholder="Поиск по номеру аудитории" value={query} onChange={e=>setQuery(e.target.value)}/></label>
 <select aria-label="Корпус" value={building} onChange={e=>setBuilding(e.target.value)}><option value="">Все корпуса</option>{buildings.map(b=><option key={b}>{b}</option>)}</select>
 <select aria-label="Этаж" value={floor} onChange={e=>setFloor(e.target.value)}><option value="">Все этажи</option>{[...new Set(rooms.map(r=>r.floor))].sort((a,b)=>a-b).map(f=><option key={f} value={f}>{f} этаж</option>)}</select>
 <select aria-label="Статус" value={status} onChange={e=>setStatus(e.target.value)}><option value="">Все статусы</option><option value="available">Доступна</option><option value="unavailable">Недоступна</option></select></div>
 <div className="tablewrap"><table><thead><tr><th>Аудитория</th><th>Корпус</th><th>Этаж</th><th>Мест</th><th>Тип</th><th>Статус</th><th/></tr></thead><tbody>{shown.map(r=><tr key={r.id}><td><strong>{roomLabel(r)}</strong></td><td>{r.building}</td><td>{r.floor} этаж</td><td>{r.capacity}</td><td>{r.type}</td><td><span className={'pill '+(r.available?'green':'amber')}>{r.available?'Доступна':'Недоступна'}</span></td><td><button onClick={()=>{setDraft({...r});setError('');setFail(false);setNotice('')}}>Изменить</button></td></tr>)}</tbody></table></div>{!shown.length&&<p className="empty">По заданным фильтрам ничего не найдено.</p>}<div className="tablefoot">Показано {shown.length} из {rooms.length} аудиторий</div></section>
 </>:<>
 <div className="stats"><Stat title="Брони на дату" value={dayBookings.length}/><Stat title="Подтверждены" value={dayBookings.filter(b=>b.status==='confirmed').length}/><Stat title="Отменены" value={dayBookings.filter(b=>b.status==='cancelled').length}/></div>
 <section className="panel"><div className="panelhead"><h2>{mode==='list'?'Список бронирований':'Занятость аудиторий'}</h2><div className="tabs"><button className={mode==='list'?'active':''} onClick={()=>setMode('list')}>Список</button><button className={mode==='occupancy'?'active':''} onClick={()=>setMode('occupancy')}><LayoutGrid size={15}/>Занятость</button></div></div>
 <div className="filters"><input aria-label="Дата" type="date" value={date} onChange={e=>setDate(e.target.value||DEMO_DATE)}/><select aria-label="Аудитория" value={bookingRoom} onChange={e=>setBookingRoom(e.target.value)}><option value="">Все аудитории</option>{rooms.map(r=><option key={r.id} value={r.id}>{roomLabel(r)}</option>)}</select></div>
 {mode==='list'?<><div className="tablewrap"><table><thead><tr><th>Номер</th><th>Аудитория</th><th>Время</th><th>Пользователь</th><th>Статус</th><th/></tr></thead><tbody>{dayBookings.map(b=><tr key={b.id}><td>{b.id}</td><td>{label(b.roomId)}</td><td>{b.start}–{b.end}</td><td>{b.user}</td><td><span className={'pill '+(b.status==='confirmed'?'green':'red')}>{b.status==='confirmed'?'Подтверждена':'Отменена'}</span></td><td><button onClick={()=>setSelected(b)}>Детали <ChevronRight size={14}/></button></td></tr>)}</tbody></table></div>{!dayBookings.length&&<p className="empty">Нет бронирований на выбранную дату.</p>}</>:<><div className="tablewrap"><table className="occupancy"><thead><tr><th>Аудитория</th>{hours.map(hr=><th key={hr}>{hr}</th>)}</tr></thead><tbody>{rooms.filter(r=>!bookingRoom||r.id===bookingRoom).map(r=><tr key={r.id}><td>{roomLabel(r)}</td>{hours.map(hr=>{const end=String(Number(hr.slice(0,2))+1).padStart(2,'0')+':00';const state=occupancy(bookings,r,date,hr,end);return <td key={hr}><span className={'slot '+(state==='Свободно'?'free':state==='Занято'?'busy':'blocked')} title={state}>{state==='Свободно'?'Своб.':state==='Занято'?'Бронь':'—'}</span></td>})}</tr>)}</tbody></table></div><div className="legend"><span className="pill green">Свободно</span><span className="pill violet">Занято</span><span className="pill amber">Недоступна</span></div></>}
 </section></>}
 </main>
 {(draft||selected)&&<div className="overlay" onClick={close}><section className="drawer" role="dialog" aria-modal="true" aria-label={draft?'Редактирование аудитории':'Детали бронирования'} onClick={e=>e.stopPropagation()}><div className="panelhead"><h2>{draft?'Редактирование':'Детали бронирования'}</h2><button aria-label="Закрыть" onClick={close}><X size={19}/></button></div>
 {draft?<form onSubmit={e=>{e.preventDefault();try{setRooms(saveRoom(rooms,draft,fail));close();setNotice('Изменения сохранены в демо-сессии.')}catch(err){setError(err instanceof Error?err.message:'Ошибка сохранения')}}}>
 <label>Номер аудитории<input value={draft.number} onChange={e=>setDraft({...draft,number:e.target.value})}/></label>
 <label>Корпус<select value={draft.building} onChange={e=>setDraft({...draft,building:e.target.value})}>{buildings.map(b=><option key={b}>{b}</option>)}</select></label>
 <div className="formrow"><label>Этаж<input type="number" value={draft.floor} onChange={e=>setDraft({...draft,floor:Number(e.target.value)})}/></label><label>Вместимость<input type="number" value={draft.capacity} onChange={e=>setDraft({...draft,capacity:Number(e.target.value)})}/></label></div>
 <label>Тип<select value={draft.type} onChange={e=>setDraft({...draft,type:e.target.value})}><option>Учебная</option><option>Лаборатория</option></select></label>
 <label>Статус<select value={draft.available?'yes':'no'} onChange={e=>setDraft({...draft,available:e.target.value==='yes'})}><option value="yes">Доступна</option><option value="no">Недоступна</option></select></label>
 <label className="checkbox"><input type="checkbox" checked={fail} onChange={e=>setFail(e.target.checked)}/> Симулировать ошибку сохранения</label>{error&&<p className="error" role="alert">{error}</p>}<div className="actions"><button type="button" onClick={close}>Отмена</button><button type="submit" className="primary">Сохранить</button></div></form>:selected&&<><dl>{[['Номер',selected.id],['Аудитория',label(selected.roomId)],['Дата',selected.date],['Время',selected.start+'–'+selected.end],['Пользователь',selected.user],['Статус',selected.status==='confirmed'?'Подтверждена':'Отменена']].map(([k,v])=><div key={k}><dt>{k}</dt><dd>{v}</dd></div>)}</dl><button className="primary" onClick={close}>Закрыть</button></>}
 </section></div>}
 </div>
}
function Stat({title,value}:{title:string;value:number}){return <div className="stat"><p>{title}</p><strong>{value}</strong></div>}
createRoot(document.getElementById('root')!).render(<StrictMode><App/></StrictMode>)
