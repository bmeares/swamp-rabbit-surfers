"""Writes tools/external/jobs.json: every external model we convert (tools/external/convert.py), with its pack,
source URL, target size and the id of our asset it could replace."""
import json
E = 'assets-src/external/'
USN = ('quaternius_ultimate_stylized_nature', 'https://quaternius.com/packs/ultimatestylizednature.html')
UN = ('quaternius_ultimate_nature', 'https://quaternius.com/packs/ultimatenature.html')
UAA = ('quaternius_ultimate_animated_animals', 'https://quaternius.com/packs/ultimateanimatedanimals.html')
QC = ('quaternius_cars', 'https://quaternius.com/packs/cars.html')
QT = ('quaternius_public_transport', 'https://quaternius.com/packs/publictransport.html')
QS = ('quaternius_modular_streets', 'https://quaternius.com/packs/modularstreets.html')
KN = ('kenney_nature-kit', 'https://kenney.nl/assets/nature-kit')
KC = ('kenney_car-kit', 'https://kenney.nl/assets/car-kit')
KR = ('kenney_city-kit-roads', 'https://kenney.nl/assets/city-kit-roads')
KS = ('kenney_city-kit-suburban_20', 'https://kenney.nl/assets/city-kit-suburban')
KK = ('kaykit_city_builder_bits', 'https://github.com/KayKit-Game-Assets/KayKit-City-Builder-Bits-1.0')
PP = ('polypizza_quaternius', 'https://poly.pizza/m/')
jobs = []
def J(id, cat, pack, src, target, replaces='', objects=None, url=None, **kw):
    j = dict(id=id, category=cat, pack=pack[0], src=E + pack[0] + '/' + src, target=target, replaces=replaces,
             source_url=url or pack[1], licence='CC0 1.0', **kw)
    if objects: j['objects'] = objects
    jobs.append(j)
ALL = 'AllModels.blend'
# trees: Ultimate Stylized Nature (hand-painted leaf-card textures)
for id, obj, h, rep in [('usn_maple_young', 'MapleTree_4', 6.1, 'red_maple_young'), ('usn_maple_medium', 'MapleTree_1', 10.9, 'red_maple_medium'),
                        ('usn_maple_mature', 'MapleTree_3', 16.0, 'red_maple_mature'), ('usn_oak_young', 'NormalTree_5', 7.6, 'willow_oak_young'),
                        ('usn_oak_medium', 'NormalTree_2', 13.6, 'willow_oak_medium'), ('usn_oak_mature', 'NormalTree_1', 20.0, 'willow_oak_mature'),
                        ('usn_pine_young', 'PineTree_4', 10.6, 'loblolly_pine_young'), ('usn_pine_medium', 'PineTree_2', 19.0, 'loblolly_pine_medium'),
                        ('usn_birch_medium', 'BirchTree_3', 10.0, ''), ('usn_birch_mature', 'BirchTree_2', 14.0, ''),
                        ('usn_bush', 'Bush', 1.1, ''), ('usn_bush_large', 'Bush_Large', 1.6, ''), ('usn_bush_flowers', 'Bush_Large_Flowers', 1.6, ''),
                        ('usn_grass_large', 'Grass_Large', 0.55, 'grass_cluster_1'), ('usn_grass_small', 'Grass_Small', 0.4, 'grass_cluster_2'),
                        ('usn_flowers_a', 'Flower_3_Clump', 0.5, 'wildflowers_black_eyed_susan'), ('usn_flowers_b', 'Flower_4_Clump', 0.6, 'wildflowers_coneflower')]:
    J(id, 'foliage', USN, ALL, {'height': h}, rep, objects=[obj])
# trees: Ultimate Nature (flat colours, seasonal variants)
for id, f, h, rep in [('un_common_medium', 'CommonTree_1', 13.6, 'willow_oak_medium'), ('un_common_medium_fall', 'CommonTree_Autumn_1', 13.6, 'willow_oak_medium_fall'),
                      ('un_pine_medium', 'PineTree_2', 19.0, 'loblolly_pine_medium'), ('un_willow_medium', 'Willow_1', 12.0, ''),
                      ('un_birch_medium', 'BirchTree_1', 10.0, ''), ('un_bush', 'Bush_1', 1.3, '')]:
    J(id, 'foliage', UN, 'Blends/%s.blend' % f, {'height': h}, rep)
for id, f, h, rep in [('kn_oak_medium', 'tree_oak', 13.6, 'willow_oak_medium'), ('kn_detailed_medium', 'tree_detailed', 10.9, 'red_maple_medium'),
                      ('kn_pine_medium', 'tree_pineTallA_detailed', 19.0, 'loblolly_pine_medium')]:
    J(id, 'foliage', KN, 'Models/GLTF format/%s.glb' % f, {'height': h}, rep)
# animals
DOG = {'walk': 'Walk', 'trot': 'Gallop', 'sit': 'Idle_2_HeadLow', 'idle': 'Idle', 'eat': 'Eating'}
WILD = {'idle': 'Idle', 'look': 'Idle_2', 'graze': 'Eating', 'walk': 'Walk', 'run': 'Gallop', 'jump': 'Gallop_Jump'}
J('uaa_deer', 'wildlife', UAA, 'glTF/Deer.gltf', {'height': 1.45}, '', clips=dict(WILD, alert='Idle_Headlow'), kind='white-tailed deer (doe)')
J('uaa_stag', 'wildlife', UAA, 'glTF/Stag.gltf', {'height': 1.9}, '', clips=dict(WILD, alert='Idle_Headlow'), kind='white-tailed deer (buck)')
J('uaa_fox', 'wildlife', UAA, 'glTF/Fox.gltf', {'height': 0.6}, '', clips=dict(WILD, look='Idle_2_HeadLow'), kind='red fox')
J('uaa_husky', 'wildlife', UAA, 'glTF/Husky.gltf', {'height': 0.75}, 'dog', clips=DOG, kind='dog (husky)')
J('uaa_shiba', 'wildlife', UAA, 'glTF/ShibaInu.gltf', {'height': 0.6}, 'dog', clips=DOG, kind='dog (shiba inu)')
J('pp_dog', 'wildlife', PP, 'Dog.glb', {'height': 0.7}, 'dog', url=PP[1] + '2kUk0QqpCg', yaw=180.0, clips={'walk': 'Walk', 'trot': 'Run', 'sit': 'Idle', 'idle': 'Idle', 'eat': 'Idle_Eating'}, kind='dog')
J('pp_raccoon', 'wildlife', PP, 'Raccoon.glb', {'height': 0.45}, '', url=PP[1] + 'xMmx6VQP3r', clips={'idle': 'Idle', 'walk': 'Walk', 'run': 'Run', 'eat': 'Idle_Eating'}, kind='raccoon')
J('pp_bunny', 'wildlife', PP, 'Bunny.glb', {'height': 0.45}, 'swamp_rabbit (procedural)', url=PP[1] + 'irZjWFARyl', clips={'sit': 'Idle', 'hop': 'Jump', 'run': 'Run', 'walk': 'Walk'}, kind='cartoon rabbit character', yaw=0.0)
J('pp_bird', 'wildlife', PP, 'Bird.glb', {'length': 0.25}, 'cardinal / blue_jay / mockingbird', url=PP[1] + 'gYYC0gYMnw', static=True, kind='static bird (no rig)')
# cars
for id, f, rep in [('q_sedan', 'NormalCar1', 'sedan'), ('q_compact', 'NormalCar2', 'sedan'), ('q_suv', 'SUV', 'small_suv'), ('q_taxi', 'Taxi', '')]:
    J(id, 'vehicles', QC, 'Blends/%s.blend' % f, {'width': 1.82}, rep, yaw=180.0)
J('q_bus', 'vehicles', QT, 'Blends/Bus.blend', {'max': 12.2}, 'greenlink_bus', yaw=90.0)
J('q_schoolbus', 'vehicles', QT, 'Blends/SchoolBus.blend', {'max': 11.0}, '', yaw=90.0)
for id, f, rep in [('k_sedan', 'sedan', 'sedan'), ('k_suv', 'suv', 'small_suv'), ('k_van', 'van', 'delivery_van'), ('k_pickup', 'truck', 'pickup'),
                   ('k_delivery', 'delivery', 'delivery_van')]:
    J(id, 'vehicles', KC, 'Models/GLB format/%s.glb' % f, {'width': 1.82}, rep, yaw=180.0)
for id, f, rep in [('kk_sedan', 'car_sedan', 'sedan'), ('kk_wagon', 'car_stationwagon', 'small_suv')]:
    J(id, 'vehicles', KK, 'addons/kaykit_city_builder_bits/Assets/gltf/%s.gltf' % f, {'width': 1.82}, rep, yaw=180.0)
# props
KKP = 'addons/kaykit_city_builder_bits/Assets/gltf/%s.gltf'
for id, pack, f, t, rep in [
        ('kk_bench', KK, KKP % 'bench', {'max': 1.8}, 'bench'), ('kk_hydrant', KK, KKP % 'firehydrant', {'height': 0.8}, ''),
        ('kk_dumpster', KK, KKP % 'dumpster', {'max': 1.9}, ''), ('kk_streetlight', KK, KKP % 'streetlight', {'height': 7.0}, 'lamp_post_cobra'),
        ('kk_traffic_light', KK, KKP % 'trafficlight_A', {'height': 5.5}, ''),
        ('q_stop_sign', QS, 'Blends/Sign_Stop.blend', {'height': 2.4}, ''), ('q_streetlight', QS, 'Blends/Streetlight_Single.blend', {'height': 7.0}, 'lamp_post_cobra'),
        ('q_traffic_light', QS, 'Blends/TrafficLight.blend', {'height': 4.5}, ''), ('qt_cone', QT, 'Blends/TrafficCone.blend', {'height': 0.7}, ''),
        ('qt_traffic_light', QT, 'Blends/TrafficLight.blend', {'height': 4.5}, ''), ('qt_sign', QT, 'Blends/TrafficSign1.blend', {'height': 2.4}, ''),
        ('k_cone', KR, 'Models/GLB format/construction-cone.glb', {'height': 0.7}, ''), ('k_stop_sign', KR, 'Models/GLB format/road-sign-stop.glb', {'height': 2.4}, ''),
        ('k_traffic_light', KR, 'Models/GLB format/traffic-light.glb', {'height': 4.5}, ''), ('k_streetlight', KR, 'Models/GLB format/light-square.glb', {'height': 7.0}, 'lamp_post_cobra'),
        ('k_dumpster', KR, 'Models/GLB format/dumpster.glb', {'max': 1.9}, ''), ('ks_planter', KS, 'Models/GLB format/planter.glb', {'max': 1.2}, 'sidewalk_planter')]:
    J(id, 'props', pack, f, t, rep)
open(__file__.replace('make_jobs.py', 'jobs.json'), 'w').write(json.dumps(jobs, indent=1))
print(len(jobs), 'jobs')
