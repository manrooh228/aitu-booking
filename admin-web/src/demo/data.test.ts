import { describe, expect, it } from 'vitest'
import { initialRooms, filterRooms, saveRoom } from './data'
describe('Demo room workflows',()=>{
 it('filters rooms by building and floor',()=>expect(filterRooms(initialRooms,'','C1.2','2','')).toHaveLength(1))
 it('saves a valid room edit without changing the original dataset',()=>{const updated=saveRoom(initialRooms,{...initialRooms[0],capacity:20});expect(updated[0].capacity).toBe(20);expect(initialRooms[0].capacity).toBe(12)})
 it('rejects invalid capacity',()=>expect(()=>saveRoom(initialRooms,{...initialRooms[0],capacity:0})).toThrow())
 it('reports a simulated save error',()=>expect(()=>saveRoom(initialRooms,initialRooms[0],true)).toThrow())
})
