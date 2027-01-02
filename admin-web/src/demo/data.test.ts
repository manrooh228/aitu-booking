import { describe, expect, it } from 'vitest'
import { initialRooms, bookings, DEMO_DATE, filterRooms, saveRoom, filterBookings, occupancy } from './data'
describe('Demo room and booking workflows',()=>{
 it('filters rooms by building and floor',()=>expect(filterRooms(initialRooms,'','C1.2','2','')).toHaveLength(1))
 it('saves a valid room edit without changing the original dataset',()=>{const updated=saveRoom(initialRooms,{...initialRooms[0],capacity:20});expect(updated[0].capacity).toBe(20);expect(initialRooms[0].capacity).toBe(12)})
 it('rejects invalid capacity',()=>expect(()=>saveRoom(initialRooms,{...initialRooms[0],capacity:0})).toThrow())
 it('reports a simulated save error',()=>expect(()=>saveRoom(initialRooms,initialRooms[0],true)).toThrow())
 it('filters bookings by room and date',()=>expect(filterBookings(bookings,DEMO_DATE,'r1')).toHaveLength(1))
 it('derives occupancy from confirmed bookings and ignores cancellations',()=>{expect(occupancy(bookings,initialRooms[0],DEMO_DATE,'14:00','15:00')).toBe('Занято');expect(occupancy(bookings,initialRooms[2],DEMO_DATE,'13:00','14:00')).toBe('Свободно')})
})
