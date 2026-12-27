export type Room = { id: string; number: string; building: string; floor: number; capacity: number; type: string; available: boolean }
export type Booking = { id: string; roomId: string; date: string; start: string; end: string; user: string; status: 'confirmed' | 'cancelled' }
export const DEMO_DATE = '2026-12-27'
export const initialRooms: Room[] = [
 {id:'r1',number:'237L',building:'C1.2',floor:2,capacity:12,type:'Учебная',available:true},
 {id:'r2',number:'201',building:'C1.1',floor:2,capacity:24,type:'Учебная',available:true},
 {id:'r3',number:'105',building:'C1.2',floor:1,capacity:18,type:'Учебная',available:true},
 {id:'r4',number:'312',building:'C1.3',floor:3,capacity:32,type:'Лаборатория',available:false},
 {id:'r5',number:'114',building:'C1.1',floor:1,capacity:16,type:'Учебная',available:true},
]
export const bookings: Booking[] = [
 {id:'BK-1042',roomId:'r1',date:DEMO_DATE,start:'14:00',end:'15:00',user:'Студент 01',status:'confirmed'},
 {id:'BK-1043',roomId:'r2',date:DEMO_DATE,start:'15:00',end:'16:00',user:'Студент 02',status:'confirmed'},
 {id:'BK-1044',roomId:'r3',date:DEMO_DATE,start:'13:00',end:'14:00',user:'Студент 03',status:'cancelled'},
 {id:'BK-1045',roomId:'r1',date:'2026-12-28',start:'10:00',end:'11:00',user:'Студент 04',status:'confirmed'},
]
export function roomLabel(r: Room) {return r.building+'.'+r.number}
export function filterRooms(rooms: Room[], query: string, building: string, floor: string, status: string) {
 return rooms.filter(r => roomLabel(r).toLowerCase().includes(query.trim().toLowerCase()) && (!building || r.building===building) && (!floor || String(r.floor)===floor) && (!status || r.available===(status==='available')))
}
export function validateRoom(room: Room, rooms: Room[]) {
 if (!room.number.trim()) return 'Укажите номер аудитории.'
 if (!Number.isInteger(room.floor)||room.floor<1||room.floor>10) return 'Этаж должен быть от 1 до 10.'
 if (!Number.isInteger(room.capacity)||room.capacity<1||room.capacity>300) return 'Вместимость должна быть от 1 до 300.'
 if (rooms.some(r=>r.id!==room.id&&r.building===room.building&&r.number.toLowerCase()===room.number.trim().toLowerCase())) return 'Аудитория с таким номером уже существует в корпусе.'
 return ''
}
export function saveRoom(rooms: Room[], draft: Room, simulateFailure = false): Room[] {
 const error=validateRoom(draft, rooms); if(error) throw new Error(error)
 if(simulateFailure) throw new Error('Не удалось сохранить изменения. Попробуйте снова.')
 return rooms.map(r=>r.id===draft.id?{...draft,number:draft.number.trim()}:r)
}
export function filterBookings(items: Booking[], date: string, roomId: string) {return items.filter(b=>(!date||b.date===date)&&(!roomId||b.roomId===roomId))}
export function occupancy(items: Booking[], room: Room, date: string, start: string, end: string) {
 if(!room.available) return 'Недоступна'
 return items.some(b=>b.roomId===room.id&&b.date===date&&b.status==='confirmed'&&b.start<end&&b.end>start)?'Занято':'Свободно'
}
