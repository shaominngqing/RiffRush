import { createApp } from 'vue'
import { createRouter, createWebHashHistory } from 'vue-router'
import App from './App.vue'
import Home from './Home.vue'
import Explore from './Explore.vue'
import Search from './Search.vue'
import Detail from './Detail.vue'
import Board from './Board.vue'
import Icon from './Icon.vue'
import WaitMark from './WaitMark.vue'
import Modal from './Modal.vue'
import Artwork from './Artwork.vue'
import EntryCard from './EntryCard.vue'
import './style.css'
import { contentRevision, refreshContent } from './client-content'

void refreshContent()
document.addEventListener('visibilitychange', () => {
  if (document.visibilityState === 'visible') {
    void refreshContent()
    contentRevision.value++
  }
})

declare module 'vue' {
  export interface GlobalComponents {
    RIcon: typeof Icon
    WaitMark: typeof WaitMark
    RModal: typeof Modal
    Artwork: typeof Artwork
    EntryCard: typeof EntryCard
  }
}
const router = createRouter({
  history: createWebHashHistory(),
  routes: [
    { path: '/', component: Home },
    { path: '/discover/:kind?', component: Explore },
    { path: '/search', component: Search },
    { path: '/set/:source/:storefront/:kind/:id', component: Detail },
    { path: '/charts', component: Board },
    { path: '/game/:id', component: () => import('./Game.vue') },
    { path: '/:pathMatch(.*)*', redirect: '/' },
  ],
  scrollBehavior: (to, from, saved) =>
    to.path === from.path &&
    (to.query.standings !== from.query.standings || (to.path === '/charts' && !saved))
      ? false
      : saved || { top: 0 },
})
createApp(App)
  .use(router)
  .component('RIcon', Icon)
  .component('WaitMark', WaitMark)
  .component('RModal', Modal)
  .component('Artwork', Artwork)
  .component('EntryCard', EntryCard)
  .mount('#app')
