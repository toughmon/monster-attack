class_name Ally
extends Body
## 영웅, 또는 드루이드가 부른 곰(hero가 null).

var hero: HeroData
var slot := -1
var level := 1
## 스킬 게이지. 100이면 쓸 수 있다.
var gauge := 0.0
## 쓰러진 영웅이 일어나기까지(초).
var revive_in := 0.0
var moving := 0.0
var move_cd := 0.0
var shield_t := 0.0
## 곰이 남아 있는 시간.
var life := INF
