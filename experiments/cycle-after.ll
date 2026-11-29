define void @kernel(ptr %out, i32 noundef %k, i32 noundef %x0, i32 noundef %x1, i32 noundef %x2) {
entry:
  %a0 = add i32 %x0, %x1
  %r0 = mul i32 %k, %a0
  %a1 = add i32 %x1, %x2
  %r1 = mul i32 %k, %a1
  %a2 = add i32 %x0, %x2
  %r2 = mul i32 %k, %a2
  %p0 = getelementptr i32, ptr %out, i64 0
  store i32 %r0, ptr %p0, align 4
  %p1 = getelementptr i32, ptr %out, i64 1
  store i32 %r1, ptr %p1, align 4
  %p2 = getelementptr i32, ptr %out, i64 2
  store i32 %r2, ptr %p2, align 4
  %p3 = getelementptr i32, ptr %out, i64 3
  store i32 %a2, ptr %p3, align 4
  ret void
}
